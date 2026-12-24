#!/usr/bin/env bash
# Checks every settings file without starting anything.   Run:  ./scripts/check.sh
# GitHub runs this by itself after every upload (.github/workflows/check.yml).
set -euo pipefail
cd "$(dirname "$0")/.."

# Uses the same versions as compose.yaml, and made-up passwords.
compose() { docker compose --env-file .env.example "$@"; }
image() { compose config --images | grep "$1"; }

echo "== Compose files"
compose config --quiet
PRIVATE_IP=10.0.0.5 compose -f compose.yaml -f compose.receive.yaml config --quiet
docker compose --env-file /dev/null -f compose.app-server.yaml config --quiet

echo "== Alert rules"
docker run --rm -v "$PWD/prometheus:/etc/prometheus:ro" --entrypoint promtool "$(image prom/prometheus)" \
  check config /etc/prometheus/prometheus.yml
docker run --rm -v "$PWD/prometheus:/etc/prometheus:ro" --entrypoint promtool "$(image prom/prometheus)" \
  test rules /etc/prometheus/tests/alerts.test.yml

echo "== Alert messages"
docker run --rm -v "$PWD/alertmanager:/etc/alertmanager:ro" --entrypoint sh "$(image prom/alertmanager)" -c \
  'sed -e "s/ALERT_EMAIL/a@example.com/" -e "s/SMTP_SERVER/localhost:25/" /etc/alertmanager/alertmanager.yml > /tmp/a.yml && amtool check-config /tmp/a.yml'

echo "== Collector"
docker run --rm -e HOST_NAME=x -e LOKI_URL=http://x -e PROMETHEUS_URL=http://x -e TEMPO_ADDRESS=x:1 \
  -v "$PWD/alloy:/etc/alloy:ro" "$(image grafana/alloy)" validate /etc/alloy/config.alloy

echo "== Loki and Tempo"
docker run --rm -v "$PWD/loki:/etc/loki:ro" "$(image grafana/loki)" -config.file=/etc/loki/config.yaml -verify-config
docker run --rm -v "$PWD/tempo:/etc/tempo:ro" "$(image grafana/tempo)" -config.file=/etc/tempo/tempo.yaml -config.verify=true

echo "== AWS files (fake AWS, free)"
./scripts/tofu.sh init -input=false > /dev/null
./scripts/tofu.sh validate
./scripts/tofu.sh test

echo "All checks passed."
