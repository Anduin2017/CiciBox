#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FW_BIN="$ROOT/firmware/firmware.factory.bin"
ESPHOME_IMAGE="${ESPHOME_IMAGE:-ghcr.io/esphome/esphome:latest}"

docker_cmd() {
  if docker info >/dev/null 2>&1; then
    docker "$@"
  else
    sudo docker "$@"
  fi
}

if [[ ! -f "$FW_BIN" ]]; then
  echo "错误：未找到 $FW_BIN，请先运行 ./scripts/compile.sh 编译固件。" >&2
  exit 1
fi

PORT="${1:-}"
if [[ -z "$PORT" ]]; then
  mapfile -t PORTS < <(ls -1 /dev/ttyACM* /dev/ttyUSB* 2>/dev/null || true)
  if [[ ${#PORTS[@]} -eq 0 ]]; then
    echo "错误：未检测到 USB 串口设备（/dev/ttyACM* 或 /dev/ttyUSB*）。" >&2
    echo "提示：请使用带数据传输功能的 USB-C 线直接连接白色主机侧面的 USB-C 口（注意：扁底座的 USB-C 口仅支持供电）。" >&2
    exit 1
  elif [[ ${#PORTS[@]} -gt 1 ]]; then
    echo "检测到多个串口设备，请显式指定目标设备：" >&2
    printf "  %s\n" "${PORTS[@]}" >&2
    echo "示例：$0 ${PORTS[0]}" >&2
    exit 1
  fi
  PORT="${PORTS[0]}"
fi

if [[ ! -e "$PORT" ]]; then
  echo "错误：串口设备 $PORT 不存在。" >&2
  exit 1
fi

echo "正在将 $FW_BIN 烧录到 $PORT（ESP32-S3，460800 baud）..."
docker_cmd run --rm \
  --device="$PORT:$PORT" \
  -v "$ROOT/firmware:/firmware:ro" \
  --entrypoint esptool \
  "$ESPHOME_IMAGE" \
  --chip esp32s3 --port "$PORT" --baud 460800 \
  write-flash 0x0 /firmware/firmware.factory.bin

echo ""
echo "烧录成功！后续步骤："
echo "  1. 设备会自动重启并点亮屏幕，显示 Cici 桌宠界面。"
echo "  2. 用手机或电脑连接设备热点：Cici Box 3 Fallback Hotspot（或 cici-box-3-xxxxxx）。"
echo "  3. 在自动弹出的配网页面中选择你的家庭 Wi-Fi 并保存。"
echo "  4. 打开 Home Assistant → 设置 → 设备与服务，认领自动发现的 ESPHome 设备 Cici Box 3。"
