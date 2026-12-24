#!/usr/bin/env bash
# Puts a backup back. REPLACES the data that is there now.
#   ./scripts/restore.sh backups/<date>          real restore
#   ./scripts/restore.sh backups/<date> test     into a separate copy, real data untouched
set -euo pipefail
cd "$(dirname "$0")/.."

FROM="${1:?usage: restore.sh backups/<date> [test]}"
PROJECT=observability
[ "${2:-}" = test ] && PROJECT=observability-test
STORES="grafana loki prometheus tempo alertmanager"
IMAGE=python:3.14.11-slim

# Damaged backup? Stop before touching anything.
(cd "$FROM" && sha256sum --check --quiet SHA256SUMS)

if [ "$PROJECT" = observability ]; then
  read -r -p "This replaces ALL current data with $FROM. Type 'restore' to go on: " answer
  [ "$answer" = restore ] || { echo "Stopped, nothing changed."; exit 1; }
fi

docker compose -p "$PROJECT" stop
docker compose -p "$PROJECT" create $STORES      # makes sure the volumes exist

for s in $STORES; do
  docker run --rm -v "${PROJECT}_${s}-data:/data" -v "./$FROM:/backup:ro" "$IMAGE" \
    sh -c "find /data -mindepth 1 -delete && tar --numeric-owner -xzf /backup/$s.tar.gz -C /data"
done

if [ "$PROJECT" = observability ]; then
  docker compose up -d
else
  # Only the storage and Grafana: a second Alertmanager would send real alerts.
  GRAFANA_PORT=3001 docker compose -p "$PROJECT" up -d loki prometheus tempo grafana
  echo "Test copy: http://localhost:3001   Remove it:  docker compose -p $PROJECT down -v"
fi
