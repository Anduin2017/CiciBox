# CiciBox 系统架构详解

## 1. 端到端语音交互时序

```mermaid
sequenceDiagram
    actor User as 用户
    participant BOX as ESP32-S3-BOX-3
    participant HA as Home Assistant
    participant STT as Whisper STT (Wyoming)
    participant LH as LightHappier /v1 + Happier
    participant TTS as WyomingBridge (Matcha-zh-en)

    Note over BOX: 7×24 纯片上待机（microWakeWord INT8, 61KB）<br/>零音频数据离开设备
    User->>BOX: "Hi Cici" / "嗨西西"
    BOX->>BOX: 停止监听、释放 I2S、本地播放 wozai.flac ("我在。")<br/>屏幕切换为【倾听】表情
    User->>BOX: "拉上书房的窗帘，顺便告诉我现在家里耗电多少？"
    BOX->>HA: 通过 ESPHome API 上传 PCM 音频流
    HA->>STT: Wyoming audio-chunk 音频流
    STT-->>HA: 识别文本（~0.3s）
    BOX->>BOX: VAD 结束，屏幕切换【思考】并播放 thinking.flac
    HA->>LH: POST /v1/chat/completions
    LH->>HA: （如需控家/查状态）调用 HA REST API 执行动作
    LH-->>HA: 返回完整中文回复文本
    HA->>TTS: Wyoming synthesize 请求
    TTS->>TTS: 清理 Markdown/实体ID -> 发音规范化 -> 按句切分流式合成
    TTS-->>HA: ~0.1s 返回首句 16kHz PCM 音频流
    HA->>BOX: 下发 TTS 音频流并切换【说话】表情
    BOX-->>User: 喇叭播放回复，播完恢复【待机】与片上唤醒
```

---

## 2. 为什么这样选型？

### 2.1 唤醒层：ESP32-S3 片上 `microWakeWord` v2
- **零隐私泄露**：不把客厅麦克风 24 小时往服务器推流，只有在芯片本地模型判定命中 `"Hi Cici"` 后，才短暂开启音频流并在检测到静音（VAD）后立刻关闭。
- **低功耗低内存**：INT8 量化模型仅 `62,400 B`（`61 KB`），`tensor_arena_size: 30000`，同时留足 PSRAM 给 `2 MB` 音频播放缓冲区。

### 2.2 语音合成（TTS）：0 显存 CPU 流式 `Matcha-Icefall zh-en`
在真实硬件落地前，我们在纯 CPU 环境下对比了三套主流本地中英开源 TTS 引擎（均为短句 21 字 / 长句 201 字实测）：

| TTS 方案 | 运行设备 | 短句耗时（21 字） | 长句耗时（201 字） | 显存占用 | 结论 |
|---|---|---:|---:|---:|---|
| 克隆语音大模型（IndexTTS / ReporterTTS） | GPU | ~1.5–4s | 易超长/排队慢 | 高 | 适合播客/高拟真场景，不适合抢答级桌宠 |
| `Kokoro-v1.1-zh`（ONNX INT8） | CPU | `4.09s` | `39.70s` | 0 | CPU 上过慢，交互等待感明显 |
| `MeloTTS zh_en`（ONNX） | CPU | `0.56s` | `6.30s` | 0 | 速度尚可，但仍有优化空间 |
| **`Matcha-Icefall zh-en` + `Vocos-16kHz`** | **CPU（4 核）** | **`0.097–0.14s`** | **`1.27–1.29s`（首包 `0.28s`）** | **0** | **30–44× 实时倍率，长句按标点分句流式吐出，最终选型** |

同时我们在 `backend/wyoming-bridge/main.py` 中增加了两层语音体验优化：
1. **Markdown 与实体 ID 清洗**：自动剔除代码块、粗体符号、`light.study_main` 等 HA 机器实体名，避免机器人念出一串下划线和符号。
2. **中英混读口语规范化**：把模型词表外的常见缩写（如 `Wi-Fi` → `无线网`、`PIR` → `红外`、`°C` → `摄氏度`、`Cici` → `西西`）提前转为自然读音，彻底避免跳词。

### 2.3 大脑层：为什么选 `LightHappier` + `Happier`？
- 传统 HA 语音管线只能做简单的一次性 Function Calling，无法记住长上下文、跨设备协作或执行复杂研发/排查任务。
- 通过 [LightHappier](https://github.com/aiursoftweb/lighthappier) 将一个持久在线的 [Happier](https://github.com/happier-dev/happier) 智能体会话暴露为标准 OpenAI `/v1/chat/completions` 接口后，桌面小盒子和手机/电脑端共享同一个持续在线的 AI 助手——你出门用手机聊到一半的事，回家对着桌宠直接就能接着说。

---

## 3. 当前架构的边界与未来演进

当前版本由 **Home Assistant 担任语音中转调度台**：
- **优点**：开箱享受 ESPHome 完整生态（网页调音量、切唤醒词、无线 OTA、HA 自动化随时调用 `assist_satellite.announce` 让桌宠主动播报家中告警）。
- **局限**：语音链路强依赖 Home Assistant——如果 HA 宕机，小盒子虽然能本地唤醒并说 `"我在。"`，但后续对话会中断。

### 未来演进方向：服务端 `aioesphomeapi` 直连网关
ESPHome Native API 中，**ESP32-S3-BOX-3 是 TCP 服务端（6053 端口）**，Home Assistant 本质上只是一个基于官方 Python 库 `aioesphomeapi` 的客户端。

```mermaid
flowchart LR
    BOX["ESP32-S3-BOX-3\n(现成 ESPHome 固件无需重写)"] <--> GW["自建轻量化语音网关\n(aioesphomeapi + STT + TTS + LightHappier)"]
    GW <--> AI["Happier AI 会话"]
    AI -. "仅在控家/查家电时按需调用" .-> HA["Home Assistant\n(纯家电执行后端)"]
```

后续可以在不改动 BOX-3 固件的前提下，在后端实现一层轻量 `aioesphomeapi` 语音网关，将桌宠语音链路与 Home Assistant 彻底解耦。
