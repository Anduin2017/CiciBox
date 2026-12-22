#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEVICE="${1:-}"
ESPHOME_IMAGE="${ESPHOME_IMAGE:-ghcr.io/esphome/esphome:latest}"

docker_cmd() {
  if docker info >/dev/null 2>&1; then
    docker "$@"
  else
    sudo docker "$@"
  fi
}

if [[ -z "$DEVICE" ]]; then
  echo "用法：$0 <设备局域网IP或mDNS域名>" >&2
  echo "示例：$0 192.168.1.100   或   $0 cici-box-3-xxxxxx.local" >&2
  exit 1
fi

mkdir -p "$ROOT/.cache"

echo "正在增量编译并通过无线 OTA 推送至 $DEVICE ..."
docker_cmd run --rm --network host \
  -v "$ROOT/esphome:/config" \
  -v "$ROOT/.cache:/cache" \
  -e PLATFORMIO_CORE_DIR=/cache/pio \
  -e ESPHOME_BUILD_PATH=/config/.esphome/build \
  "$ESPHOME_IMAGE" run /config/cici-box3.yaml --device "$DEVICE" --no-logs
