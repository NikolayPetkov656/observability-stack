#!/usr/bin/env bash
# Installs Docker Engine + Compose on Ubuntu from Docker's official repository.
# Run as root:  sudo ./install-docker.sh <user allowed to use docker>
# Safe to run more than once.
set -euo pipefail

DOCKER_USER="${1:?usage: install-docker.sh <username>}"
export DEBIAN_FRONTEND=noninteractive

# 1. Trust Docker's signing key, so apt can verify that packages are genuine.
apt-get update -q
apt-get install -y -q ca-certificates curl
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc

# 2. Add Docker's repository (picks the right Ubuntu release and CPU type itself).
. /etc/os-release
cat > /etc/apt/sources.list.d/docker.sources <<EOF
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: ${UBUNTU_CODENAME:-$VERSION_CODENAME}
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF

# 3. Install the engine and Compose.
apt-get update -q
apt-get install -y -q docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# 4. Start now and on every boot.
systemctl enable --now docker

# 5. Let this user run docker without sudo.
#    Note: this is equivalent to giving them root on this machine.
usermod -aG docker "$DOCKER_USER"

docker --version
docker compose version
