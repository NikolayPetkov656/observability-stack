#!/usr/bin/env bash
# Runs OpenTofu in a container, so nothing needs installing.
#   ./scripts/tofu.sh init | test | plan | apply | destroy
# "plan" only shows. "apply" creates things and costs money.
set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p "$HOME/.aws" # your AWS login lives here
TTY=(); [ -t 0 ] && [ -t 1 ] && TTY=(-it)
EMAIL=$(sed -n 's/^ALERT_EMAIL=//p' .env 2>/dev/null | tr -d "\"'\r" || true)

exec docker run --rm "${TTY[@]}" \
  -v "$PWD:/project" -w /project/aws \
  -v "$HOME/.aws:/root/.aws" \
  -v observability-tofu:/tofu -e TF_DATA_DIR=/tofu \
  -e AWS_PROFILE -e TF_VAR_alert_email="$EMAIL" \
  ghcr.io/opentofu/opentofu:1.13.13 "$@"
