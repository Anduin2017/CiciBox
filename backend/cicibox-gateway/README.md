# CiciBoxGateway（脱离 Home Assistant 的独立全链路流式语音网关）

`CiciBoxGateway` 使用官方 `aioesphomeapi` 直接接管 `ESP32-S3-BOX-3` 的 `6053` 端口——**无需改动 BOX-3 任何一行 ESPHome 固件，也无需 Home Assistant 在线**。即使 Home Assistant 宕机，你依然可以直接对着墙上/桌上的小盒子喊 `"Hi Cici"` 聊天、查资料，甚至让 AI 帮你远程排查并修复 Home Assistant！

## 核心能力

1. **全链路真·流式低延迟开口**：
   - 本地 `WebRTC VAD` 精准判断说完话停顿；
   - 通过 Wyoming 协议调用 STT（`wyoming-whisper` 或自建 WhisperX）；
   - 以 `stream: true` SSE 流式调用 `LightHappier /v1/chat/completions`（或任意 OpenAI 兼容接口）；
   - 实时按标点分句 → Wyoming `matcha-zh-en`（~0.08s/句）→ 常驻低延迟 `ffmpeg` 48 kHz 单声道 FLAC 管道 → HTTP Chunked 边下边播，**第一句刚吐完立刻开口，后面边想边无缝接上**；
   - 工具调用停顿期间自动喂静音帧保活，防止 ESP32 HTTP 读超时。
2. **局域网控制接口（`:10401`）**：
   - `GET /health`：返回设备连接态、最近一轮各阶段耗时（STT / 首 Token / 首包出声 / 总耗时）
   - `POST /api/announce`：让小盒子主动语音播报（支持 `{"text": "...", "stream": true}`）
   - `POST /api/stop`：远程一键秒打断闭嘴（墙上 86 盒按不到物理键时尤其实用）
   - `POST /api/volume`：调整媒体音量（`{"volume": 0.95}`）

## 启用方式

在 `backend/.env` 中填好 `BOX3_IP`、`PUBLIC_HTTP_BASE_URL` 和 `CICIBOX_LLM_API_KEY`，然后启动 `direct` Profile：

```bash
cd backend
docker compose --profile direct up -d --build
```

> **注意**：如果之前已在 Home Assistant 里认领过这台 BOX-3，请先在 HA 的 ESPHome 集成中将其**停用**（无需删除），避免 HA 与独立网关同时订阅 `6053` 端口导致重复响应。
