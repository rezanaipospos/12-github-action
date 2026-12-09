#!/usr/bin/env bash
# Di Manager: build image dari /home/ubuntu/app-src, push ke registry lokal, deploy stack.
# Dipanggil dari GitHub Actions lewat SSH, atau manual untuk uji.
set -euo pipefail

REGISTRY="${REGISTRY:?REGISTRY wajib (contoh 10.40.1.10:5000)}"
IMAGE_TAG="${IMAGE_TAG:?IMAGE_TAG wajib (contoh abc1234)}"
STACK_FILE="${STACK_FILE:-/home/ubuntu/stack-ticketing.yml}"
STACK_NAME="${STACK_NAME:-ticketing}"
APP_SRC="${APP_SRC:-/home/ubuntu/app-src}"
DO_DEPLOY="${DO_DEPLOY:-true}"

if [[ ! -d "$APP_SRC" ]]; then
  echo "Folder app-src tidak ada di ${APP_SRC}. Selesaikan track 11 (salin app-src ke Manager) dulu." >&2
  exit 1
fi

if [[ ! -f "$STACK_FILE" ]]; then
  echo "Stack file tidak ditemukan: ${STACK_FILE}" >&2
  exit 1
fi

for svc in cinema layout checkout payment bank; do
  echo "=== Building ${svc}-svc:${IMAGE_TAG} ==="
  docker build -f "${APP_SRC}/services/Dockerfile" \
    --build-arg "SERVICE=${svc}" \
    -t "${REGISTRY}/${svc}-svc:${IMAGE_TAG}" \
    "$APP_SRC"
  docker push "${REGISTRY}/${svc}-svc:${IMAGE_TAG}"
done

echo "=== Building ticketing-ui:${IMAGE_TAG} ==="
docker build -f "${APP_SRC}/apps/ticketing-ui/Dockerfile" \
  -t "${REGISTRY}/ticketing-ui:${IMAGE_TAG}" \
  "${APP_SRC}/apps/ticketing-ui"
docker push "${REGISTRY}/ticketing-ui:${IMAGE_TAG}"

echo "=== Catalog registry ==="
curl -sf "http://${REGISTRY}/v2/_catalog" | jq .

if [[ "$DO_DEPLOY" == "true" ]]; then
  echo "=== Deploy stack ${STACK_NAME} ==="
  REGISTRY="$REGISTRY" IMAGE_TAG="$IMAGE_TAG" \
    docker stack deploy --resolve-image always -c "$STACK_FILE" "$STACK_NAME"
  docker stack services "$STACK_NAME"
else
  echo "=== DO_DEPLOY=false — lewati stack deploy ==="
fi

echo "[OK] build/push selesai (tag=${IMAGE_TAG})."
