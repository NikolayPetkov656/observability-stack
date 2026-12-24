#!/usr/bin/env bash
# Saves all stored data to backups/<date>.   Run:  ./scripts/backup.sh
# Storage pauses for a few seconds. Nothing is lost: Alloy waits and catches up.
set -euo pipefail
cd "$(dirname "$0")/.."

PROJECT=observability
STORES="grafana loki prometheus tempo alertmanager"
IMAGE=python:3.14.11-slim        # already here for the demo apps, has tar
DEST="backups/$(date +%Y-%m-%d_%H%M%S)"
mkdir -p "$DEST"

# Always start the storage again, even if the backup fails halfway.
trap 'docker compose start $STORES' EXIT
docker compose stop $STORES

pids=()
for s in $STORES; do
  docker run --rm -v "${PROJECT}_${s}-data:/data:ro" -v "./$DEST:/backup" "$IMAGE" \
    tar --numeric-owner -czf "/backup/$s.tar.gz" -C /data . &
  pids+=($!)
done
for pid in "${pids[@]}"; do wait "$pid"; done   # stops here if one failed

(cd "$DEST" && sha256sum -- *.tar.gz > SHA256SUMS)
echo "Backup ready: $DEST ($(du -sh "$DEST" | cut -f1))"
