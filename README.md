# phtunnel releases

Binary releases and one-line node installer for `phtunnel`.

## Install a node

```sh
curl -fsSL https://github.com/jiku-app/phtunnel-releases/releases/latest/download/install.sh | bash -s -- --token 'ph1.YOUR_TOKEN'
```

Options:
- Pass any `phnode install` flags (e.g. `--dry-run`, `--init systemd|procd|none`, `--prefix`, `--state`).
- Pin a specific version with `PHNODE_VERSION=0.1.0`.
