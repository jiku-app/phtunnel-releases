#!/bin/sh
# phtunnel node one-line installer
# Usage:
#   curl -fsSL https://github.com/jiku-app/phtunnel-releases/releases/latest/download/install.sh | bash -s -- --token 'ph1....'
#   curl -fsSL https://github.com/jiku-app/phtunnel-releases/releases/latest/download/install.sh | sh -s -- --token 'ph1....'
#
# Environment overrides:
#   PHNODE_REPO      GitHub releases repo (default: jiku-app/phtunnel-releases)
#   PHNODE_VERSION   Specific version to install, e.g. 0.1.0 (default: latest)
#   PHNODE_BASE_URL  Custom download base URL (overrides PHNODE_REPO)

set -eu

REPO="${PHNODE_REPO:-jiku-app/phtunnel-releases}"
VERSION="${PHNODE_VERSION:-}"
if [ -n "${PHNODE_BASE_URL:-}" ]; then
    BASE_URL="${PHNODE_BASE_URL%/}"
elif [ -n "$VERSION" ]; then
    BASE_URL="https://github.com/${REPO}/releases/download/v${VERSION#v}"
else
    BASE_URL="https://github.com/${REPO}/releases/latest/download"
fi

err() {
    printf 'phnode-install: error: %s\n' "$*" >&2
    exit 1
}

log() {
    printf 'phnode-install: %s\n' "$*"
}

fetch() {
    url="$1"
    dest="$2"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL "$url" -o "$dest"
    elif command -v wget >/dev/null 2>&1; then
        wget -qO "$dest" "$url"
    else
        err "neither curl nor wget is installed"
    fi
}

fetch_stdout() {
    url="$1"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL "$url"
    elif command -v wget >/dev/null 2>&1; then
        wget -qO- "$url"
    else
        err "neither curl nor wget is installed"
    fi
}

detect_arch() {
    os="$(uname -s)"
    [ "$os" = "Linux" ] || err "unsupported OS: $os (only Linux is supported)"

    machine="$(uname -m)"
    case "$machine" in
        x86_64|amd64)
            echo "linux_amd64"
            ;;
        aarch64|arm64)
            # Handle 32-bit userland on 64-bit ARM kernels (e.g., Raspberry Pi OS 32-bit)
            if command -v getconf >/dev/null 2>&1 && [ "$(getconf LONG_BIT 2>/dev/null || echo 64)" = "32" ]; then
                echo "linux_arm7"
            else
                echo "linux_arm64"
            fi
            ;;
        armv7l|armv7*)
            echo "linux_arm7"
            ;;
        armv6l|armv6*)
            echo "linux_arm6"
            ;;
        mipsel|mipsle)
            echo "linux_mipslesoftfloat"
            ;;
        *)
            err "unsupported CPU architecture: $machine"
            ;;
    esac
}

if [ $# -eq 0 ]; then
    err "missing arguments (expected at least --token 'ph1....')"
fi

ARCH="$(detect_arch)"
log "detected platform: ${ARCH} ($(uname -m))"

if [ -z "$VERSION" ]; then
    VERSION="$(fetch_stdout "${BASE_URL}/VERSION" | tr -d '[:space:]')"
    [ -n "$VERSION" ] || err "failed to determine version from ${BASE_URL}/VERSION"
else
    VERSION="${VERSION#v}"
fi

ARTIFACT="phnode_${VERSION}_${ARCH}"
BIN_URL="${BASE_URL}/${ARTIFACT}"
SUMS_URL="${BASE_URL}/SHA256SUMS"

TMPDIR="$(mktemp -d /tmp/phnode-install.XXXXXX)"
cleanup() {
    rm -rf "$TMPDIR"
}
trap cleanup EXIT INT TERM

log "downloading ${ARTIFACT} from ${BASE_URL}..."
fetch "$BIN_URL" "${TMPDIR}/${ARTIFACT}"

if command -v sha256sum >/dev/null 2>&1; then
    log "verifying SHA256 checksum..."
    fetch "$SUMS_URL" "${TMPDIR}/SHA256SUMS"
    EXPECTED="$(awk -v f="$ARTIFACT" '$2 == f { print $1; exit }' "${TMPDIR}/SHA256SUMS")"
    [ -n "$EXPECTED" ] || err "checksum entry for ${ARTIFACT} not found in SHA256SUMS"
    ACTUAL="$(sha256sum "${TMPDIR}/${ARTIFACT}" | awk '{ print $1 }')"
    [ "$EXPECTED" = "$ACTUAL" ] || err "checksum mismatch for ${ARTIFACT} (expected ${EXPECTED}, got ${ACTUAL})"
    log "checksum OK (${ACTUAL})"
else
    log "warning: sha256sum not found, skipping checksum verification"
fi

chmod 0755 "${TMPDIR}/${ARTIFACT}"
log "running binary selftest..."
"${TMPDIR}/${ARTIFACT}" selftest

log "installing phnode service..."
if [ "$(id -u)" -eq 0 ]; then
    "${TMPDIR}/${ARTIFACT}" install "$@"
elif command -v sudo >/dev/null 2>&1; then
    sudo "${TMPDIR}/${ARTIFACT}" install "$@"
else
    err "must run as root (or have sudo installed)"
fi
