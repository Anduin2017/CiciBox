#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ESPHOME_DIR="$ROOT/esphome"
CACHE_DIR="$ROOT/.cache"
FW_DIR="$ROOT/firmware"
ESPHOME_IMAGE="${ESPHOME_IMAGE:-ghcr.io/esphome/esphome:latest}"

docker_cmd() {
  if docker info >/dev/null 2>&1; then
    docker "$@"
  else
    sudo docker "$@"
  fi
}

mkdir -p "$CACHE_DIR" "$FW_DIR"

echo "[1/3] 使用 ESPHome 容器编译 $ESPHOME_DIR/cici-box3.yaml ..."
docker_cmd run --rm \
  -v "$ESPHOME_DIR:/config" \
  -v "$CACHE_DIR:/cache" \
  -e PLATFORMIO_CORE_DIR=/cache/pio \
  -e ESPHOME_BUILD_PATH=/config/.esphome/build \
  "$ESPHOME_IMAGE" compile /config/cici-box3.yaml

echo "[2/3] 导出固件镜像到 $FW_DIR ..."
BUILD_DIR="$ESPHOME_DIR/.esphome/build/cici-box-3/build"
if [[ -w "$BUILD_DIR/firmware.factory.bin" ]]; then
  cp -f "$BUILD_DIR/firmware.factory.bin" "$FW_DIR/firmware.factory.bin"
  cp -f "$BUILD_DIR/firmware.ota.bin" "$FW_DIR/firmware.ota.bin"
else
  sudo cp -f "$BUILD_DIR/firmware.factory.bin" "$FW_DIR/firmware.factory.bin"
  sudo cp -f "$BUILD_DIR/firmware.ota.bin" "$FW_DIR/firmware.ota.bin"
  sudo chown -R "$(id -u):$(id -g)" "$FW_DIR"
fi

echo "[3/3] 生成 SHA256SUMS ..."
(
  cd "$ROOT"
  sha256sum \
    firmware/firmware.factory.bin \
    firmware/firmware.ota.bin \
    esphome/wakewords/hi_cici.tflite \
    esphome/wakewords/hi_cici.json \
    esphome/sounds/wozai.flac \
    esphome/sounds/thinking.flac \
    > "$FW_DIR/SHA256SUMS"
)

echo "编译完成！产物清单："
ls -lh "$FW_DIR/firmware.factory.bin" "$FW_DIR/firmware.ota.bin"
cat "$FW_DIR/SHA256SUMS"
