# CiciBox 系统架构详解

## 1. 默认架构：独立全链路流式直连（零 Home Assistant 依赖）

ESPHome Native API 中，**ESP32-S3-BOX-3 自己是 TCP 服务端（6053 端口）**。本仓库内置的 `CiciBoxGateway` 直接使用官方 Python 库 `aioesphomeapi` 接管盒子，将 STT、LLM SSE、Matcha TTS 与 48 kHz FLAC 编码全部串成一条实时流水线：

```mermaid
sequenceDiagram
    actor User as 用户
    participant BOX as ESP32-S3-BOX-3 (:6053)
    participant GW as CiciBoxGateway (:10401)
    participant STT as Whisper STT (Wyoming)
    participant LH as LightHappier /v1 (SSE) + Happier
    participant TTS as WyomingBridge (Matcha-zh-en)

    Note over BOX: 7×24 纯片上待机（microWakeWord INT8, 61KB）<br/>零音频字节离开设备
    User->>BOX: "Hi Cici" / "嗨西西"
    BOX->>BOX: 停止监听、释放 I2S、本地播 wake_ding.flac (~180ms 清脆双音)<br/>并发切【倾听】RoboEyes 竖眸
    User->>BOX: 提出问题或下达指令
    BOX->>GW: API_AUDIO 上传 16kHz 16-bit PCM 流
    GW->>GW: 本地 WebRTC VAD 检测到说完停顿 (~900ms)
    GW-->>BOX: VOICE_ASSISTANT_STT_VAD_END (盒子切【思考】播 thinking.flac)
    GW->>STT: Wyoming 识别音频
    STT-->>GW: 识别文本 (~0.3–1.0s)
    GW->>LH: POST /v1/chat/completions (stream: true)
    loop 实时逐句流水线
        LH-->>GW: SSE 增量吐出字词 -> 遇标点立刻切出第 N 句
        GW->>TTS: Wyoming synthesize (Matcha-zh-en, ~0.08s/句)
        TTS-->>GW: 16kHz PCM
        GW->>GW: 喂入常驻低延迟 ffmpeg -> 48kHz 单声道 FLAC
        Note over GW,BOX: 第 1 句出流 (~46ms) 即刻发 TTS_END URL<br/>BOX-3 通过 HTTP Chunked 边下边播，后续句子无缝接在同条流里
    end
    GW-->>BOX: HTTP Chunked EOF -> 播完自动切回【待机】与片上唤醒
```

### 全链路流式的两个关键实现细节
1. **首句才触发切换表情**：在 LLM 思考/调用工具期间，网关不急着下发 URL，盒子保持思考表情与呼吸提示音；直到第 1 句完成 Matcha 合成并经 `ffmpeg` 输出首包 `fLaC` 帧（约 `+0.13s`）才通知盒子开播。
2. **工具停顿静音保活**：如果 AI 说到一半停顿几秒去调用外部工具，网关每隔 `1.5s` 自动向 `ffmpeg` 注入 `120ms` 静音帧保活，防止 ESP32 HTTP 客户端读超时断流。

---

## 2. 为什么这样选型？

### 2.1 唤醒层：ESP32-S3 片上 `microWakeWord` v2
- **零隐私泄露**：平时 24 小时待机不向任何服务端发包，仅在片上模型命中 `"Hi Cici"` 后短时开麦。
- **极轻资源占用**：INT8 模型仅 `61 KB`（`tensor_arena_size: 30000`），把 16 MB PSRAM 留给 `2 MB` 音频播放缓冲。

### 2.2 语音合成（TTS）：0 显存 CPU 流式 `Matcha-Icefall zh-en`
在纯 CPU 环境下对比了主流本地开源中英 TTS（短句 21 字 / 长句 201 字实测）：

| TTS 方案 | 运行设备 | 短句耗时（21 字） | 长句耗时（201 字） | 显存占用 | 结论 |
|---|---|---:|---:|---:|---|
| 克隆语音大模型（IndexTTS / ReporterTTS） | GPU | ~1.5–4s | 排队慢 | 高 | 适合高拟真播客，不适合抢答级桌宠 |
| `Kokoro-v1.1-zh`（ONNX INT8） | CPU | `4.09s` | `39.70s` | 0 | CPU 上过慢 |
| `MeloTTS zh_en`（ONNX） | CPU | `0.56s` | `6.30s` | 0 | 速度尚可但仍有余量 |
| **`Matcha-Icefall zh-en` + `Vocos-16kHz`** | **CPU（4 核）** | **`0.07–0.14s`** | **`1.27–1.29s`** | **0** | **30–44× 实时倍率，流式单句 ~0.08s，最终选型** |

`backend/wyoming-bridge/main.py` 还内置了 Markdown/实体 ID 清洗与中英混读口语规范化（如 `Wi-Fi` → `无线网`、`°C` → `摄氏度`、`Cici` → `西西`）。

### 2.3 大脑层：为什么选 `Happier` + `LightHappier`？
- 通过 [LightHappier](https://github.com/aiursoftweb/lighthappier) 把持续在线的 [Happier](https://github.com/happier-dev/happier) 智能体会话暴露为标准 OpenAI SSE `/v1/chat/completions` 接口，桌宠与手机/电脑端共享完整上下文和全部工具能力（包括但不限于按需调用 Home Assistant API 控家、查日志、修服务器等）。

---

## 3. 备选模式：Home Assistant Assist 管线

如果你本身更偏好让 Home Assistant 统一管理所有语音设备（例如使用 HA 原生意图快控、网页滑动条与自动化），同一份 `esphome/cici-box3.yaml` 固件无需做任何修改即可直接被 Home Assistant 自动发现：

- **切换方式**：停掉 `cicibox-gateway`（避免两边同时订阅 `6053` 端口），在 `backend/` 中执行 `docker compose --profile ha up -d` 并在 HA 中启用 `Cici Box 3` 设备与 Assist 管线即可。
- **两种模式取舍**：
  - **独立流式网关（默认）**：首句即播延迟极低、不依赖 HA 存活（HA 挂了也能用盒子让 AI 修 HA）、自带 `/api/stop` 远程打断与 `/api/announce` 播报接口；
  - **Home Assistant Assist 模式**：直接融入 HA 设备页与原生意图引擎，但强依赖 HA 在线且当前 HA 管线需等完整回复生成后再 TTS。
