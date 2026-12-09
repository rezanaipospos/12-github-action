#!/usr/bin/env bash
# Validasi lokal file stack sebelum merge (tanpa deploy).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STACK="${1:-$ROOT/stack/stack-ticketing.yml}"

if [[ ! -f "$STACK" ]]; then
  echo "Stack tidak ditemukan: $STACK" >&2
  exit 1
fi

# Pastikan interpolasi REGISTRY/IMAGE_TAG ada dan tidak memuat literal secret.
if ! grep -q '\${REGISTRY}' "$STACK"; then
  echo "Stack harus memakai image \${REGISTRY}/... (jangan hardcode host registry)." >&2
  exit 1
fi

if grep -Eiq 'NEW_RELIC_LICENSE_KEY=|AWS_SECRET|BEGIN OPENSSH PRIVATE KEY|password:' "$STACK"; then
  echo "Stack tampak memuat secret/kredensial. Pindahkan ke Docker secret / GitHub Secrets." >&2
  exit 1
fi

if docker compose version >/dev/null 2>&1; then
  REGISTRY=127.0.0.1:5000 IMAGE_TAG=ci-check \
    docker compose -f "$STACK" config >/dev/null
  echo "[OK] docker compose config lolos: $STACK"
elif command -v docker-compose >/dev/null 2>&1; then
  REGISTRY=127.0.0.1:5000 IMAGE_TAG=ci-check \
    docker-compose -f "$STACK" config >/dev/null
  echo "[OK] docker-compose config lolos: $STACK"
else
  echo "[OK] pemeriksaan dasar lolos (Docker Compose tidak tersedia di PATH): $STACK"
fi
