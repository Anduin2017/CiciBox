# WyomingBridge（独立社区快照）

> **说明**：本目录是从 Aiursoft 内部仓库 `InternalImages/WyomingBridge` 拷贝并适配公开 `python:3.12-slim` 基础镜像的独立快照，目的是方便社区在 `git clone` 本仓库后无需任何私有镜像即可通过 `docker compose up -d --build` 一键复现。本快照不保证与内部仓库实时同步。

## 核心能力

1. **内置 0 显存极速中英本地 TTS（`matcha-zh-en`）**：
   - 镜像构建时自动下载 `sherpa-onnx` 的 `matcha-icefall-zh-en` 与 `vocos-16khz-univ.onnx` 权重；
   - 纯 CPU 运行，短句合成耗时约 `0.10–0.14s`，长句自动按标点分句流式推流给 Home Assistant；
   - 内置 Markdown / Home Assistant 实体 ID 清理与常见英文缩写口语规范化（可在 `main.py` 的 `_MATCHA_WORD_REPLACEMENTS` 中按需增删）。
2. **可选上游 OpenAI 兼容 STT / TTS 桥接**：
   - 如已有自建 WhisperX（`/v1/audio/transcriptions`）或自定义克隆音色 TTS（`/v1/audio/speech` + `/api/voices`），只需在环境变量中填入 `STT_BASE_URL` / `TTS_BASE_URL` 即可通过同一个 `10400` 端口统一暴露给 Home Assistant。

## 本地运行单元测试

```bash
python3 -m unittest discover -s . -p "test_*.py" -v
```
