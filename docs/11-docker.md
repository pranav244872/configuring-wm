# 11 — Docker (Manual Start)

Date: 2026-12-27 · Tested on Docker `29.10.x` (official repos)

## Packages

```sh
sudo pacman -S --needed docker docker-compose docker-buildx
```

- **`docker`**: engine + CLI (`containerd`, `runc`).
- **`docker-compose`**: Compose v5 CLI (`docker compose`).
- **`docker-buildx`**: BuildKit builder plugin (needed for `RUN --mount=...` cache mounts in modern Dockerfiles).

## Configuration

### 1. Log rotation (`/etc/docker/daemon.json`)

Keep only bounded log rotation on the HDD (no `systemd-resolved` DNS/BIP overrides, since `NetworkManager` manages `/etc/resolv.conf` directly and `systemd-resolved` stays disabled):

```json
{
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "10m",
    "max-file": "5"
  }
}
```

### 2. Group access without root boot overhead

```sh
sudo usermod -aG docker "$USER"
sudo systemctl disable docker.service docker.socket containerd.service
```

- Log out and log back in (or run `newgrp docker` in an existing shell) so the `docker` group takes effect for passwordless `docker` CLI calls.
- Because all three systemd units remain disabled at boot, nothing Docker-related slows startup or idle memory.

## Usage

Start/stop the daemon manually only when needed:

```sh
sudo systemctl start docker
docker info
docker compose up -d
# When finished:
sudo systemctl stop docker containerd docker.socket
```
