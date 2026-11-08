# 语言支持与模型说明

## SenseVoiceSmall

[官方说明](https://github.com/FunAudioLLM/SenseVoice#introduction)列出的
SenseVoiceSmall 语言为普通话、粤语、英语、日语和韩语。“50 多种语言”描述的是
研究项目，不代表此发布检查点支持全部语言。

`auto` 只在模型支持范围内识别语言，不会增加语言能力。`nospeech` 是特殊标签，
不是口语种类。支持范围也见
[sherpa-onnx v1.13.8 配置](https://github.com/k2-fsa/sherpa-onnx/blob/v1.13.8/sherpa-onnx/csrc/offline-sense-voice-model-config.cc)。
即使语言受支持，识别准确率也不作保证。

## Whisper 多语言模型

法语、德语、西班牙语、葡萄牙语和意大利语使用本地 **Whisper small INT8**，
不是仅支持英语的 `small.en`。模型通过现有 sherpa-onnx CPU 环境运行，
不需要云服务或额外 ASR 包。

[OpenAI 语言表](https://github.com/openai/whisper/blob/main/whisper/tokenizer.py#L10-L26)
列出以上语言；[官方模型说明](https://github.com/openai/whisper#available-models-and-languages)
区分多语言 `small` 与英语专用 `small.en`。压缩包约 639 MB，准备脚本只安装经校验的
INT8 编码器、解码器和 tokenizer。Whisper 通常比 SenseVoice 更慢。

## 语言路由

| `-Language` | 语言 | `-Backend auto` 默认模型 |
|---|---|---|
| `zh` | 普通话 | SenseVoiceSmall |
| `en` | 英语 | SenseVoiceSmall |
| `ja` | 日语 | SenseVoiceSmall |
| `ko` | 韩语 | SenseVoiceSmall |
| `yue` | 粤语 | SenseVoiceSmall |
| `fr` | 法语 | Whisper small |
| `de` | 德语 | Whisper small |
| `es` | 西班牙语 | Whisper small |
| `pt` | 葡萄牙语 | Whisper small |
| `it` | 意大利语 | Whisper small |
| `auto` | 自动识别 | SenseVoiceSmall |

`-Language auto` 默认继续使用 SenseVoice。若需自动识别新增语言，指定
`-Backend whisper -Language auto`。葡萄牙语的口音与地区差异可能影响准确率；
`pt` 不是单独的地区模型。

```powershell
# 法语会自动使用 Whisper。
pwsh -NoProfile -File .\Invoke-VideoSrt.ps1 `
  -InputPath 'D:\Videos\french.mkv' -Language fr -InstallMissing

# 使用多语言 Whisper 自动识别。
pwsh -NoProfile -File .\Invoke-VideoSrt.ps1 `
  -InputPath 'D:\Videos\unknown.mp4' -Backend whisper -Language auto -InstallMissing
```

`-Backend sensevoice -Language fr` 会明确报错。此 Whisper small 检查点使用旧版
99 语言词表，不含后续新增的 `yue` 标记；粤语请指定 SenseVoice。

## 行为差异

- sherpa-onnx 的 Whisper 自动识别需传 `language=""`；本脚本会将 `auto` 映射为空值。
  参见[接口](https://github.com/k2-fsa/sherpa-onnx/blob/v1.13.8/sherpa-onnx/python/sherpa_onnx/offline_recognizer.py#L1205-L1215)
  和[解码逻辑](https://github.com/k2-fsa/sherpa-onnx/blob/v1.13.8/sherpa-onnx/csrc/offline-whisper-greedy-search-decoder.cc#L53-L71)。
- Whisper 执行 `task="transcribe"`，输出原语言，不翻译成英语。
- 自动语言识别按片段进行，不保证整段视频的语言判断；短句、静音和混合语种容易误判。
- Whisper 不提供 SenseVoice 的情绪／事件标签，对应字段为 `null`，不推测补齐。
  Zipformer 音乐检测仍可使用，除非指定 `-SkipMusic`。
- 当前 Whisper 导出使用 VAD 时间和估算分句，不做逐词强制对齐；token 时间列表可能为空。
- 后端、模型和配置参与断点身份；切换模型不会复用另一模型的结果。

新增多语言后端时核对的来源日期：2026-09-23。
