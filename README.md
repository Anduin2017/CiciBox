# CiciBox

> **一个真正跑在你桌面上的开源 AI 桌宠——基于 ESP32-S3-BOX-3 + Home Assistant + Happier，彻底代替小爱同学。**

![Cici 桌宠表情预览](docs/assets/cici-pet-faces-preview.png)

CiciBox 将乐鑫 **ESP32-S3-BOX-3** 改造成一台 **全本地、零云端录音、0.1 秒级开口、可深度控家又能执行复杂任务的 AI 语音桌宠**：

- **代替小爱同学**：告别云端轮询、误唤醒抢答与智障回复；接入 [Home Assistant](https://www.home-assistant.io/) 即可用自然语言控制全屋米家/HomeKit/Zigbee 设备。
- **真正有“大脑”**：通过 [LightHappier](https://github.com/aiursoftweb/lighthappier) 接入 [Happier](https://github.com/happier-dev/happier) 智能体会话——不仅能拉窗帘、查全屋功耗和传感器历史，还能陪你聊技术、查资料、干运维活。
- **硬件级隐私**：自研精修的 `"Hi Cici"` 片上唤醒词模型（`microWakeWord` v2，仅 `61 KB`）7×24 运行在 ESP32-S3 芯片本地。待机时**零音频字节离开设备**，机身还带物理静音断麦键。
- **0 显存极速发声 + 全链路真·流式开口**：内置基于 `sherpa-onnx` + `Matcha-Icefall zh-en` 的流式 `WyomingBridge`（纯 CPU **~0.1 秒**出声、零显存占用），配合独立网关 `CiciBoxGateway` 支持 **LLM SSE 实时分句 → 边合成 → HTTP Chunked 48 kHz FLAC 边下边播**，第一句吐出立刻开口！
- **双模式可选（HA 管线 / 独立直连网关）**：既可以走 Home Assistant 原生 Assist 管线，也可以启用本仓库自带的 **`CiciBoxGateway` 独立流式网关**——**就算 Home Assistant 彻底宕机，墙上的小盒子依然照常在线，甚至能帮你远程修 HA**。
- **可爱桌宠交互**：7 套 `320×240` 满屏表情状态机（待机、倾听、思考、说话、计时结束、异常、启动），搭配本地低延迟 `"我在。"` 唤醒应答音与思考呼吸提示音。

---

## 整体架构

```mermaid
flowchart LR
    BOX["ESP32-S3-BOX-3\n(ESPHome + 片上 Hi Cici 唤醒\n+ 满屏桌宠表情 + 本地提示音)"]
    HA["Home Assistant\n(Assist 语音管线调度\n+ 全屋家电实体)"]
    STT["语音转文字 (STT)\nwyoming-whisper / 自建 WhisperX"]
    TTS["极速离线 TTS (0 显存)\nWyomingBridge (Matcha-zh-en)"]
    LH["LightHappier (/v1)\nOpenAI 兼容桥接"]
    HAPPIER["Happier AI 会话\n(大语言模型 + 工具调用)"]

    BOX -- "1. 唤醒后上传语音流" --> HA
    HA -- "2. Wyoming STT" --> STT
    STT -- "3. 识别文本" --> HA
    HA -- "4. Extended OpenAI Conversation" --> LH
    LH <--> HAPPIER
    HAPPIER -. "5a. 控家/查状态时调用 HA API" .-> HA
    LH -- "5b. 最终回复文本" --> HA
    HA -- "6. Wyoming TTS" --> TTS
    TTS -- "7. 流式合成音频" --> HA
    HA -- "8. 下发播报 + 切换说话表情" --> BOX
```

> 更细致的时序分析、延迟拆解与未来解耦 HA 的直连演进思路，详见 [架构设计文档](docs/ARCHITECTURE.md)。

---

## 硬件准备

| 项目 | 建议规格 | 注意事项 |
|---|---|---|
| **主机** | **乐鑫官方 `ESP32-S3-BOX-3` 或 `ESP32-S3-BOX-3B`** | 务必选择乐鑫原版套件（16MB Flash + 16MB PSRAM + ES8311/ES7210 音频芯片）。不要购买引脚与音频芯片不同的第三方魔改板，无法直接刷入本固件。 |
| **数据线** | 带数据传输能力的 USB-C 线（如普通 USB-A 转 C 数据线或雷电/全功能 C-to-C 线） | 刷机时必须**直接插在白色主机侧面的 USB-C 口**！附带的扁底座（DOCK）USB-C 口**仅支持 5V 供电，不走数据**。 |
| **后端主机** | 任意 Linux 主机 / NAS / 迷你主机（4 核 CPU + 2 GB 内存即可流畅运行） | 无需独立 GPU 即可跑满本地 `Matcha-Icefall` 极速 TTS；若有 GPU 可选配 WhisperX 获得更高中文识别精度。 |

---

## 仓库目录说明

本仓库仅托管**我们自研或深度定制的声明式代码、刷写工具与避坑文档**；对于 Home Assistant、LightHappier、Whisper 等成熟外部开源项目，直接通过 Docker 拉取官方镜像。

```text
CiciBox/
├── LICENSE                         # MIT 开源协议
├── README.md                       # 本文件（项目介绍与一键复现指南）
├── esphome/                        # ESP32-S3-BOX-3 完整 ESPHome 声明式固件
│   ├── cici-box3.yaml              # 已调优：Wi-Fi 防卡顿、喇叭 0.80 防爆音、无竞态本地音效、满屏无豆腐块表情
│   ├── images/                     # 7 张 320×240 桌宠表情 PNG
│   ├── sounds/                     # 本地 48kHz 单声道 FLAC 音效（wozai.flac / thinking.flac）
│   └── wakewords/                  # 自训精修 v2 "Hi Cici" INT8 模型（61 KB）及配置
├── scripts/                        # 零本地依赖的容器化编译/刷写/OTA/日志脚本
│   ├── compile.sh                  # 编译固件并生成 SHA256SUMS
│   ├── flash-usb.sh                # USB-C 一键首刷（自动识别 /dev/ttyACM*）
│   ├── ota-update.sh               # 无线 OTA 增量更新（~30 秒生效）
│   └── logs.sh                     # 串口或无线实时日志排查
├── backend/
│   ├── docker-compose.yml          # 一键拉起全套后端（支持默认 HA 模式与 --profile direct 独立流式直连模式）
│   ├── .env.example                # 环境变量模板
│   ├── wyoming-bridge/             # 深度定制的 Wyoming 极速 TTS/STT 桥接服务快照（纯 CPU 0 显存）
│   └── cicibox-gateway/            # 脱离 HA 的独立全链路流式语音网关（aioesphomeapi + VAD + 实时分句 FLAC 流）
└── docs/
    ├── ARCHITECTURE.md             # 端到端架构与延迟拆解
    ├── WAKEWORD_TRAINING.md        # "Hi Cici" 自定义片上唤醒词训练与压测报告
    └── TROUBLESHOOTING.md          # 真实落地 8 大硬核踩坑与根治方案
```

---

## 快速复现指南

### 第 1 步：克隆仓库并启动后端服务

```bash
git clone https://github.com/Anduin2017/CiciBox.git
cd CiciBox/backend
cp .env.example .env
# 按需修改 .env 中的端口或自建 STT/TTS 地址
docker compose up -d --build
```

启动后将拥有以下服务：
- **Home Assistant**：`http://<主机IP>:8123`
- **WyomingBridge（本地极速 Matcha-zh-en TTS）**：`<主机IP>:10400`
- **Wyoming Whisper（中文 STT）**：`<主机IP>:10300`
- **LightHappier（Happier → OpenAI `/v1` 桥接）**：`http://<主机IP>:5000`

### 第 2 步：配置 LightHappier 与 Home Assistant

1. **配置 LightHappier**：参考 [LightHappier 文档](https://github.com/aiursoftweb/lighthappier) 连接你的 [Happier](https://github.com/happier-dev/happier) 服务，并在设置中配置：
   - `OpenAI-Compatible API Key`（自定义访问密钥）
   - `OpenAI API Default Session ID`（目标 AI 会话 ID）
2. **在 Home Assistant 中添加语音组件**（设置 → 设备与服务）：
   - 添加 **Wyoming Protocol** → 填入 `<主机IP>:10400`（获得极速中文 TTS `matcha-zh-en`）。
   - 添加 **Wyoming Protocol** → 填入 `<主机IP>:10300`（获得中文 STT；如果你已在 `WyomingBridge` 中配置了自建 `STT_BASE_URL`，则 10400 端口会同时提供 STT 和 TTS，无需重复添加 10300）。
   - 通过 HACS 安装 [Extended OpenAI Conversation](https://github.com/jekalmin/extended_openai_conversation)，将 Base URL 指向 `http://<主机IP>:5000/v1`，API Key 填第 1 步设置的密钥，Model 填 `default`（或具体会话 ID）。
3. **创建 Assist 语音管线**（设置 → 语音助手 → 添加助手）：
   - 对话代理：选择刚配好的 `Extended OpenAI Conversation`
   - 语音转文字（STT）：选择 Whisper（语言选中文）
   - 文字转语音（TTS）：选择 `matcha-zh-en`
   - 将该管线设为**首选（Preferred）**。

### 第 3 步：编译并 USB 首刷 BOX-3 固件

> 不需要在本机安装 Python / ESP-IDF，脚本会自动调用 `ghcr.io/esphome/esphome:latest` 容器。

```bash
cd CiciBox

# 1. 编译固件（首次拉取 ESP-IDF 约需数分钟，后续有 .cache 增量编译仅需 ~30 秒）
./scripts/compile.sh

# 2. 用带数据传输功能的 USB-C 线直接连接【白色主机侧面 USB-C 口】，一键烧录
./scripts/flash-usb.sh
```

> 若串口无法进入下载模式：按住主机侧面 **Boot** 键，点按一次 **Reset** 键后松开 Boot，再重新执行 `./scripts/flash-usb.sh`。

### 第 4 步：配网、认领与对话

1. 烧录完成后设备自动重启，屏幕亮起显示 Cici 桌宠界面。
2. 手机连接热点 **`Cici Box 3 Fallback Hotspot`**（或 `cici-box-3-xxxxxx`），在配网页面输入你的家庭 Wi-Fi 密码。
3. 打开 Home Assistant → **设置 → 设备与服务**，认领自动发现的 **ESPHome · Cici Box 3**，确认其唤醒词为 `Hi Cici`（`On device`）、助手为首选管线。
4. 对着盒子喊 **`Hi Cici`**（或 **`嗨西西`**）→ 盒子立刻回复 **「我在。」** → 说出你的指令即可！

### 日常微调与无线 OTA

后续修改桌宠表情（替换 `esphome/images/*.png`）、调整唤醒灵敏度（修改 `esphome/wakewords/hi_cici.json` 的 `probability_cutoff`）或更新配置后，无需插线，一条命令无线升级：

```bash
./scripts/ota-update.sh <BOX3的局域网IP>
```

查看实时日志排查问题：

```bash
./scripts/logs.sh <BOX3的局域网IP 或 /dev/ttyACM0>
```

---

## 踩坑总结与进阶文档

从零把这块板子打磨到“不卡顿、不爆音、不断句、零误唤醒、秒级出声”，我们在真实硬件上踩平了不少隐蔽的坑，全部整理在了文档里：

- **[踩坑排障全记录（TROUBLESHOOTING.md）](docs/TROUBLESHOOTING.md)**：涵盖底座仅供电、Wi-Fi 省电导致播放卡顿、喇叭超过 `0.80` 破音、I2S 音效抢占竞态、中文字幕豆腐块、CPU TTS 选型实测对比、长回复流式截断排查等 8 个真实问题与根治方案。
- **[自定义唤醒词训练报告（WAKEWORD_TRAINING.md）](docs/WAKEWORD_TRAINING.md)**：如何用纯 CPU 训出 `0/23` 硬负样本误触发的专属 `microWakeWord` v2 模型。
- **[系统架构详解（ARCHITECTURE.md）](docs/ARCHITECTURE.md)**：完整数据流、延迟拆解与后续架构演进方向。

---

## 引用与致谢（成熟外部开源项目）

本项目站在以下优秀开源项目的肩膀上，后端编排直接引用其官方镜像与文档：

- **[Home Assistant](https://github.com/home-assistant/core)** — 开源智能家居平台与 Assist 语音管线框架
- **[ESPHome](https://github.com/esphome/esphome)** — 声明式 ESP32 固件框架与 BOX-3 驱动支持
- **[Happier](https://github.com/happier-dev/happier)** & **[LightHappier](https://github.com/aiursoftweb/lighthappier)** — AI Agent 会话平台及 OpenAI 兼容 `/v1` 桥接层
- **[Extended OpenAI Conversation](https://github.com/jekalmin/extended_openai_conversation)** — Home Assistant 自定义 OpenAI 兼容对话接入组件
- **[sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx)** — 提供高性能本地 ONNX `Matcha-Icefall zh-en` 中英语音合成引擎
- **[wyoming-faster-whisper](https://github.com/rhasspy/wyoming-faster-whisper)** — 开源 Wyoming 协议本地语音识别服务
- **[microWakeWord](https://github.com/kahrendt/microWakeWord)** — ESP32 片上 INT8 低功耗唤醒词训练与推理框架

---

## 后续规划（Roadmap）

- [x] **服务端独立直连网关 + 全链路流式开口（已落地 `backend/cicibox-gateway/`）**：基于 `aioesphomeapi` 直接接管 BOX-3 的 `6053` 端口，彻底解耦 Home Assistant，支持 LLM SSE → 实时分句 → Matcha TTS → HTTP Chunked 48 kHz FLAC 首句即播，并提供 `/api/stop`、`/api/announce`、`/api/volume` 控制接口。
- [ ] **全双工 + `esp_aec` 语音打断（Barge-In）**：利用 `ES7210` 硬件回环通道实现说话过程中喊 `"Hi Cici"` 随时语音打断。
- [ ] **SENSOR 底座外设接入**：启用套件自带的毫米波存在雷达（人来自动亮屏、人走息屏）、温湿度传感器与红外发射器。

---

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。欢迎 Fork、魔改和提交 PR，一起做出更好玩的桌面 AI 小宠物！
