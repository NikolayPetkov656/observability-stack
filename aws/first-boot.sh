#!/usr/bin/env bash
# Runs once, when the server starts for the first time. Log: /var/log/cloud-init-output.log
set -euo pipefail

# 1. Wait for the data disk (AWS connects it just after the start).
DISK="/dev/disk/by-id/nvme-Amazon_Elastic_Block_Store_${replace(volume_id, "-", "")}"
for _ in $(seq 60); do [ -e "$DISK" ] && break; sleep 5; done
[ -e "$DISK" ] || { echo "data disk not found"; exit 1; }

# 2. Format it only if it is truly empty.
#    blkid says "2" for empty AND for unreadable, so first prove we can read it.
dd if="$DISK" of=/dev/null bs=1M count=16 status=none || { echo "cannot read disk"; exit 1; }
CODE=0; blkid -p "$DISK" || CODE=$?
case $CODE in
  0) echo "disk has data, keeping it" ;;
  2) mkfs.ext4 -L data "$DISK" ;;
  *) echo "cannot read disk"; exit 1 ;;
esac

# 3. Docker keeps its volumes here, so all our data lands on this disk.
mkdir -p /var/lib/docker
grep -q '^LABEL=data ' /etc/fstab || echo 'LABEL=data /var/lib/docker ext4 defaults 0 2' >> /etc/fstab
mount /var/lib/docker

# 4. Same Docker installer as on the PC.
echo '${install_docker}' | base64 -d > /root/install-docker.sh
bash /root/install-docker.sh ubuntu
