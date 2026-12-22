# "Hi Cici" 自定义片上唤醒词（microWakeWord v2）训练与实测报告

本仓库 `esphome/wakewords/` 中自带已训练并验证通过的 `"Hi Cici"` / `"嗨西西"` INT8 片上唤醒模型（`hi_cici.tflite`，仅 `61 KB`）。如果你想直接沿用，无需重新训练；如果你想训练自己的专属唤醒词（例如 `"Hi Jarvis"`、`"你好小七"`），可参考以下完整配方与防误触发经验。

---

## 1. v2 精修训练配方（解决初版语种/合成器捷径问题）

我们在纯 CPU 环境下使用开源 [microWakeWord](https://github.com/kahrendt/microWakeWord) v2 `MixedNet` 架构完成了两代训练：

- **模型结构**：`MixedNet`（`pointwise_filters=64,64,64,64`、`mixconv_kernel_sizes=[5],[7,11],[9,15],[23]`、`first_conv_filters=32`、`stride=3`）
- **正样本（1,272 条）**：
  - `1,200` 条 Edge-TTS 中英双语多声线（21 种声线 × 语速/音高微调）
  - `72` 条跨合成器 gTTS 中英正样本（用于打破单一合成器的声学指纹）
- **同声线硬负样本（1,668 条，最关键的防误触发秘诀）**：
  - 使用**与正样本完全相同的 21 个 Edge-TTS 声线 + gTTS**，合成 `1,668` 条中英易混淆词与日常家居中文语句（如 `Hi Siri`、`Hi Kitty`、`小爱同学`、`嘻嘻`、`海西`、`西红柿`、开关灯/空调/窗帘等常见对话）。
  - 在训练配置中给硬负样本分配高权重：`sampling_weight: 8.0`、`penalty_weight: 2.0`，迫使模型不能靠“听到中文/听到 Edge-TTS 音色就触发”走捷径。
- **官方通用负样本**：4 组共约 `25 GB` 的真实语音与环境噪声特征集（`speech`、`dinner_party`、`no_speech`、`dinner_party_eval`）。
- **数据增强与训练超参**：
  - 270 条 MIT RIR 室内房间混响卷积增强
  - SpecAugment 时频遮罩（`time=5×2, freq=5×2`）
  - 12,000 步分阶段学习率衰减（前 8,000 步 `1e-3`，后 4,000 步 `5e-4`）

---

## 2. 流式 INT8 量化模型实测表现

- **产出模型**：`esphome/wakewords/hi_cici.tflite`（`62,400 B` / `61 KB`，算力需求仅 `0.025 M MACs`）
- **SHA-256**：`fe15200364df791ddcffbead9be3b9601aa2b9da6aef6dea83d3713531196e63`
- **流式量化集指标**：在 `probability_cutoff = 0.86` 时，漏检率 `FRR = 0.0000`、环境误触发 `FAPH = 0.000 次/小时`。

### v1（无中文硬负样本）→ v2（加入同声线硬负样本）对比压测

以下测试全部采用**训练阶段从未见过的声线**以及**从未见过的独立 TTS 引擎（IndexTTS）**，并通过与 ESP32 比特精确一致的 `pymicro-features` + `ai-edge-litert` 流式推理逐帧验证：

| 测试集 | v1 初版 | v2 精修版（本仓库当前版本） |
|---|---|---|
| **未见过的中英新声线喊 `Hi Cici`**（含 ±20% 变速 / +15dB 加噪） | 11/11 触发 | **11/11 触发（峰值概率 `0.977–0.996`）** |
| **跨引擎未知合成器喊 `Hi Cici` / `嗨西西`** | 未测 | **双语均 `0.996` 秒级触发** |
| **19 条中英易混淆词与日常中文负样本**（`Hi Siri` / `小爱同学` / `嘻嘻` / `拉上书房的窗帘` 等） | 9/19 误触发（`47.4%`） | **0/19 误触发（`0.0%`，多数被压到 `0.080`）** |
| **4 条跨引擎中文负样本** | 未测 | **0/4 误触发（全员 `0.080`）** |

> 注：英语读音与 `Hi Cici` 完全同音的 `Hi CC`（`/haɪ siː-siː/`）会触发；粤语读法 `嗨西西`（`sai-sai`）因声母韵母不同不会触发，均符合语音学预期。

---

## 3. 日常灵敏度调优

打开 `esphome/wakewords/hi_cici.json`，修改 `probability_cutoff`：

```json
"micro": {
  "probability_cutoff": 0.78,
  "sliding_window_size": 3,
  "feature_step_size": 10,
  "tensor_arena_size": 30000,
  "minimum_esphome_version": "2024.7.0"
}
```

- **默认配置说明**：得益于 v2 精修版将硬负样本分数压低至 `0.080` 左右，出厂已将阈值与滑窗调优为 `0.78` / `sliding_window_size: 3`，兼顾极速唤醒与零误触发。
- **觉得离远一点仍偏严**：可进一步微调至 `0.72` – `0.75`。
- **电视/人声背景偶尔误触发**：调高至 `0.86` – `0.92`（并可恢复 `sliding_window_size: 5`）。

保存后无需插线，执行无线 OTA 约 30 秒生效：

```bash
./scripts/ota-update.sh <BOX3的局域网IP>
```

---

## 4. 训练环境避坑提示

如果你在现代 Python 环境下复现 `microWakeWord` 训练管线，注意两个常见依赖坑：
1. **`datasets 5.x` 触发 `torchcodec` 与事件循环报错**：将 HuggingFace `datasets` 锁版本至 **`datasets==3.6.0`**，并直接下载 MIT RIR WAV 文件即可规避。
2. **缺少运行期辅助依赖**：构建训练容器时需提前安装 `tensorboard`、`audio_metadata`、`webrtcvad-wheels`。
