---
name: model-prepare
description: 准备本地 SenseVoice、Whisper 或 Qwen3-TTS 环境与模型，默认存放于 D:\ai\.runtime。用于检查、安装或更新语音识别和语音合成模型。
---

# 模型准备

为 `video-srt` 和 `video-summary` 检查或准备本地环境与模型，不处理媒体。
默认目录为 `D:\ai\.runtime`，ASR 和 Qwen-TTS 使用独立 Python 环境。

```powershell
pwsh -NoProfile -File 'D:\source_git\demystify\skills\model-prepare\scripts\Setup-ModelPrepare.ps1' `
  -InstallMissing
```

## 安装与更新

- 仅检查和复用本地缓存：不加 `-InstallMissing`。
- 用户授权安装或下载后，才加 `-InstallMissing`。
- 默认更新全部已安装模型：仅加 `-UpdateModels` 时，更新目标目录中已有的所有
  ASR 和 Qwen3-TTS 模型，不下载原本未安装的可选模型。它不更新 Python 包或重建环境。
- 只更新部分模型时，显式使用 `-Component`、`-Backend` 或 `-TtsModel` 收窄范围。
- ASR 模型更新后仍须通过 `models.json` 中的 SHA-256 校验；要更换权重版本，
  必须先同步更新清单。
- Qwen 更新使用官方仓库的 `main` 版本；先暂存并检查模型和 tokenizer，再替换旧文件。

SenseVoice 支持中、英、日、韩和粤语；Whisper small 支持多语言 CPU 识别。
SenseVoice 可通过 `-Device nvidia-gpu` 使用 NVIDIA DirectML，并严格校验实际
适配器和执行提供程序，不允许静默回退 CPU。
可用 `-Backend` 和 `-Language` 选择识别后端及语言。`-RuntimeDir` 可更改目录，
`-ModelSourceDir` 可导入已校验的 ASR 模型，`-SkipMusic` 可跳过音乐检测器。
`-UpdateModels` 不能与 `-ModelSourceDir` 同用。

## Qwen3-TTS

Qwen 使用独立的 Python 3.12 CPU 环境，为 `video-summary` 提供语音合成：

```powershell
pwsh -NoProfile -File 'D:\source_git\demystify\skills\model-prepare\scripts\Setup-ModelPrepare.ps1' `
  -Component qwen-tts -InstallMissing
```

更新所有已安装的 Qwen3-TTS 检查点：

```powershell
pwsh -NoProfile -File 'D:\source_git\demystify\skills\model-prepare\scripts\Setup-ModelPrepare.ps1' `
  -Component qwen-tts -UpdateModels
```

默认 `-TtsModel auto` 优先复用现有 1.7B 或 0.6B CustomVoice；都没有时下载 1.7B。
更新时，`auto` 会处理全部已安装检查点；可用 `customvoice-0.6b`、`voicedesign`
或 `base` 只指定一个检查点。
模型位于 `D:\ai\.runtime\models`，环境位于 `D:\ai\.runtime\qwen-cpu-env`。
模型目录需包含 `speech_tokenizer`；准备脚本会检查或下载共用 tokenizer。

上游模型：[CustomVoice](https://huggingface.co/Qwen/Qwen3-TTS-12Hz-1.7B-CustomVoice)、
[VoiceDesign](https://huggingface.co/Qwen/Qwen3-TTS-12Hz-1.7B-VoiceDesign)、
[Base](https://huggingface.co/Qwen/Qwen3-TTS-12Hz-1.7B-Base)、
[12Hz tokenizer](https://huggingface.co/Qwen/Qwen3-TTS-Tokenizer-12Hz)。
