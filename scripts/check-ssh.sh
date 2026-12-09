#!/usr/bin/env bash
# Verifikasi SSH ke Swarm Manager dengan key lokal (sama yang akan diunggah ke GitHub Secrets).
set -euo pipefail

SSH_KEY="${SSH_KEY:-}"
SWARM_HOST="${SWARM_HOST:-}"
SWARM_USER="${SWARM_USER:-ubuntu}"

if [[ -z "$SSH_KEY" || -z "$SWARM_HOST" ]]; then
  echo "Usage: SSH_KEY=path/to/key SWARM_HOST=<mgr-public-ip> [SWARM_USER=ubuntu] $0" >&2
  exit 1
fi

chmod 600 "$SSH_KEY" 2>/dev/null || true

ssh -i "$SSH_KEY" \
  -o BatchMode=yes \
  -o StrictHostKeyChecking=accept-new \
  -o ConnectTimeout=15 \
  "${SWARM_USER}@${SWARM_HOST}" \
  "hostname && docker node ls && curl -sf http://127.0.0.1:5000/v2/_catalog >/dev/null && echo 'registry: ok'"

echo "[OK] SSH + Swarm Manager + registry lokal siap."
