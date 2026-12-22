#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET="${1:-}"
ESPHOME_IMAGE="${ESPHOME_IMAGE:-ghcr.io/esphome/esphome:latest}"

docker_cmd() {
  if docker info >/dev/null 2>&1; then
    docker "$@"
  else
    sudo docker "$@"
  fi
}

if [[ -z "$TARGET" ]]; then
  mapfile -t PORTS < <(ls -1 /dev/ttyACM* /dev/ttyUSB* 2>/dev/null || true)
  if [[ ${#PORTS[@]} -eq 1 ]]; then
    TARGET="${PORTS[0]}"
  else
    echo "用法：$0 <设备IP | cici-box-3-xxxxxx.local | /dev/ttyACM0>" >&2
    exit 1
  fi
fi

if [[ "$TARGET" == /dev/* ]]; then
  docker_cmd run --rm -it \
    --device="$TARGET:$TARGET" \
    -v "$ROOT/esphome:/config" \
    "$ESPHOME_IMAGE" logs /config/cici-box3.yaml --device "$TARGET"
else
  docker_cmd run --rm -it --network host \
    -v "$ROOT/esphome:/config" \
    "$ESPHOME_IMAGE" logs /config/cici-box3.yaml --device "$TARGET"
fi
