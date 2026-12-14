# 视频字幕使用说明

## 组成与运行环境

| 文件 | 用途 |
|---|---|
| `scripts\Invoke-VideoSrt.ps1` | 转录入口 |
| `scripts\Setup-VideoSrt.ps1` | 检查媒体工具并调用 `model-prepare` |
| `scripts\transcribe.py` | 提取音频、识别、断点续跑并生成字幕 |

要求 Windows x64、PowerShell 5.1 或 7、CPython 3.11–3.14 x64、FFmpeg 和
FFprobe。ASR 默认运行于 CPU，不需要 CUDA、PyTorch 或独立 GPU。
依赖安装在 `D:\ai\.runtime\venv`，模型位于 `D:\ai\.runtime\models`。
默认字幕输出为 `D:\ai\.runtime\output`，M4A 临时目录为
`D:\Downloads\Transfer\m4a`。

SenseVoice 可选 Intel NPU／GPU（OpenVINO）或 AMD／NVIDIA GPU（DirectML）。
只有用户授权并指定加速器时才安装对应依赖。Whisper 不支持此加速适配器。

## 安装和检查

```powershell
# 获准后安装缺少的工具、依赖和模型。
pwsh -NoProfile -File .\scripts\Setup-VideoSrt.ps1 -InstallMissing

# 从已下载的目录导入经校验的 ASR 模型。
pwsh -NoProfile -File .\scripts\Setup-VideoSrt.ps1 `
  -InstallMissing -ModelSourceDir 'D:\Models'

# 只检查本地环境，不安装或下载。
pwsh -NoProfile -File .\scripts\Setup-VideoSrt.ps1
```

安装使用 `winget` 的精确包 ID `Python.Python.3.12` 和 `Gyan.FFmpeg`，不升级已有系统软件。
若 `winget` 不可用或受策略限制，脚本会报错并要求手动安装，不会改用未知来源。
ASR 模型只从官方发布源获取，并按
`skills\model-prepare\scripts\models.json` 中的 SHA-256 校验；仅处理清单所需文件。
哈希用于固定模型字节，不代表上游签名或准确性保证。重新分发前请查看模型许可。

默认准备所选 ASR 模型、Silero VAD 和 Zipformer 音频标签模型。
Whisper 压缩包约 639 MB，只在选用 Whisper 时需要；只安装清单指定的 INT8 文件。
成功准备后可离线运行。

## 常用命令

```powershell
# 单个视频
pwsh -NoProfile -File .\scripts\Invoke-VideoSrt.ps1 `
  -InputPath 'D:\Videos\Lecture [1].mp4' -Language en

# 第二条音轨
pwsh -NoProfile -File .\scripts\Invoke-VideoSrt.ps1 `
  -InputPath 'D:\Videos\movie.mkv' -AudioStream 1 -Language zh

# 递归处理目录
pwsh -NoProfile -File .\scripts\Invoke-VideoSrt.ps1 `
  -InputPath 'D:\Videos\Series' -OutputDirectory 'D:\Subtitles' `
  -Recurse -Threads 2 -Language zh
```

法、德、西、葡、意语会自动使用 Whisper。未知语言需要宽范围自动识别时指定
`-Backend whisper -Language auto`；单独 `-Language auto` 仍使用 SenseVoice。
Whisper 通常较慢，不提供 SenseVoice 情绪／事件标签；当前导出使用 VAD 时间，
不提供逐词对齐。详见[语言支持](languages.md)。

## 参数

| 参数 | 默认值 | 说明 |
|---|---|---|
| `-InputPath` | 必填 | 视频文件或目录；按字面路径处理，不支持通配符 |
| `-OutputDirectory` | `<RuntimeDir>\output` | 输出目录，与原视频分开 |
| `-Language` | `auto` | `auto`、`zh`、`en`、`ja`、`ko`、`yue`、`fr`、`de`、`es`、`pt`、`it` |
| `-Backend` | `auto` | `auto`、`sensevoice` 或 `whisper` |
| `-Device` | `cpu` | `cpu`、`npu`、`intel-gpu`、`amd-gpu`、`nvidia-gpu`；加速器仅适用于 SenseVoice |
| `-GpuDeviceId` | `-1` | 自动选择匹配显卡，或指定 OpenVINO／DirectML 序号 |
| `-AudioStream` | `0` | 从 0 开始的音轨序号，范围 0–100 |
| `-Threads` | `4` | CPU 推理线程数，范围 1–32 |
| `-ChunkSeconds` | 自动 | `DESKTOP-T5820` 的 CPU 为 1800，其他 CPU 为 300，AMD／NVIDIA DirectML 为 900，OpenVINO 为 300；可显式指定 30–1800 秒 |
| `-Recurse` | 关闭 | 递归处理子目录 |
| `-InstallMissing` | 关闭 | 允许安装缺少的依赖和下载模型 |
| `-UpdateModels` | 关闭 | 更新选中的模型文件，不更新 Python 包 |
| `-AllowAacEncode` | 关闭 | 允许将非 AAC／ALAC 音频有损转成 AAC |
| `-SkipMusic` | 关闭 | 跳过音乐检测及其辅助的漏语音恢复 |
| `-Force` | 关闭 | 允许替换归本工具所有、且校验匹配的旧产物 |
| `-PythonPath` | 自动检测 | 创建环境所用的 Python |
| `-ModelSourceDir` | 无 | 导入已有模型缓存 |
| `-RuntimeDir` | `D:\ai\.runtime` | 环境和模型目录 |
| `-TempAudioDirectory` | `D:\Downloads\Transfer\m4a` | 临时 M4A 目录；每次运行使用独立子目录并在退出时清理 |

`Setup-VideoSrt.ps1` 提供安装、Python／模型目录、后端、语言和设备等准备参数，
不接收转录输入参数。

## 输出与续跑

每个视频生成同名 `.srt`、`.asr.json`、`.manifest.json`；除非指定
`-SkipMusic`，还会生成 `.music.json`。提取的 M4A 仅为临时文件，默认存放于
`D:\Downloads\Transfer\m4a` 的独立子目录，任务退出时自动清理；中间识别文件和断点
保存在输出目录的 `.video-srt` 中。清单是完成记录；部分文件或检查点不代表任务成功。

相同命令可复用匹配的完成结果和识别分块；M4A 会重新提取。输入、模型或设置变更会使旧结果失效。
递归处理保留相对目录；同名文件冲突会报错，不会静默覆盖。
`-Force` 也不会覆盖无关文件、手工编辑的字幕或强制重算完全相同的结果。

清单中的 `performance` 是本次运行的阶段耗时和缓存统计；
`execution` 记录实际 ASR 设备及 CPU 阶段。只命中缓存时可能没有新的执行记录，
不能当作性能基准。NPU 计数器按模型实例累计，目录任务中会跨文件累加。

## 加速与计时

```powershell
pwsh -NoProfile -File .\scripts\Invoke-VideoSrt.ps1 `
  -InputPath 'D:\Videos\episode.mkv' -Language zh -Device npu `
  -OutputDirectory 'D:\Benchmarks\npu-cold' -InstallMissing
```

只有 SenseVoice 神经网络运行在所选加速器；滤波、CTC 解码、VAD、Zipformer 和
FFmpeg 仍用 CPU。OpenVINO 会校验目标设备，不允许静默换设备或 CPU 回退。
AMD／NVIDIA 通过 DXGI 序号选择适配器，并分别校验厂商 ID `0x1002`／`0x10DE`；
`-GpuDeviceId` 可明确指定。
DirectML 每个模型节点都须由 `DmlExecutionProvider` 执行。
DirectML 当前使用固定 `batch=1`；在已验证的 GTX 1060 3GB 上，更大的批量会降低吞吐。
当 Windows 主机名为 `DESKTOP-T5820` 时，CPU SenseVoice 使用固定 `batch=3`；
该主机的 Xeon W-2235 在 `-ChunkSeconds 1800 -Threads 4` 下吞吐最高，
并应优先使用 CPU 而不是 NVIDIA GPU。其他主机保持 CPU `batch=4` 和
300 秒自动分块，除非该主机另有实测配置。较大分块会降低中断恢复粒度。
目录批量应使用一次入口调用，从而跨文件复用模型加载。

NPU 使用固定帧数的静态模型桶和真实长度掩码，超长输入报错，不截断语音，也不修改原模型。
CPU 与 NPU 的计算差异可能导致识别结果不同。首次编译可能需数分钟，缓存位于
`<RuntimeDir>\openvino-cache`。Intel GPU 使用 FP32 推理提示。

基准需保持模型、语言、音轨、线程及音乐设置相同；冷启动与热缓存分开记录，
热测试使用新的输出目录。缓存命中不算推理；完成结果复用和 `-Force` 都不是基准。
RTF 为墙钟秒数／媒体秒数。编译、安装、预处理和 CPU 阶段不得算作 NPU 推理；
墙钟时间也不能证明功耗下降。驱动问题需用户手动处理，本技能不安装驱动。

## 剪切报告抽帧性能

以下仅适用于用户要求剪切建议或截图报告时的 FFmpeg 抽帧，不改变 ASR 设备选择。

`DESKTOP-T5820` 使用 NVIDIA NVDEC 解码截图：

```powershell
ffmpeg -hide_banner -loglevel error `
  -hwaccel cuda -hwaccel_output_format cuda `
  -ss 120 -t 60 -i 'D:\Videos\episode.mp4' `
  -vf 'hwdownload,format=nv12,fps=1/2,scale=480:-2,tile=6x5:padding=4:margin=4' `
  -frames:v 1 -y 'contact-sheet.png'
```

- 同一剧集的多个截图请求放在一个 worker 内串行执行；不同剧集最多并行 2 个
  worker。使用输入级快速定位（`-ss` 在 `-i` 前）。
- 固定的5个4K源视频、11张联系图负载中，NVDEC 2-worker 平均 `220.755` 秒；
  CPU单worker为 `356.737` 秒，CPU 3-worker自动线程平均约 `277.771` 秒。
  NVDEC 2-worker 相比CPU单worker减少约 `38.1%`，相比最快CPU方案减少约
  `20.5%`。
- NVDEC解码器在2-worker时平均约99%利用率；3–5 worker没有可重复的吞吐提升，
  只增加显存和CPU峰值。CPU/NVDEC生成的11张PNG在该基准中SHA-256完全相同。
- NVDEC烟雾测试失败时记录原因并使用CPU 3-worker、FFmpeg自动线程。不要把失败的
  硬件解码输出当作空画面。GPU、驱动或FFmpeg版本变化后重新测试。
- 粗筛、缩小范围和0.25秒边界确认仍有顺序依赖；只并行同一轮中彼此独立的剧集，
  不能让多个进程写同一输出文件。

## 时间轴与精度

M4A 是提取音频；SRT 时间对应视频播放时间，不是拼接后的语音时间。
容器时间戳和音轨延迟可能影响同步；异常时检查清单中的时间映射。
ASR 可能误识人名、口音、歌词、重叠语音或噪声；长句拆分时间是估算值。
VAD 可能漏掉短句或特殊表达。音乐／语音分数只是粗略证据，不是精确剪切点。
静音可能产生空 SRT，应检查 `no_speech` 状态。

剪切建议报告规则和剧集专属策略见[技能说明](../SKILL.md#剪切建议报告)。

## 验证与排错

```powershell
python -m unittest discover -s .\tests -p 'test_*.py' -v
```

| 问题 | 处理 |
|---|---|
| 缺少环境或模型 | 获准后使用 `-InstallMissing`；也可导入已校验缓存 |
| M4A 不支持的音频编码 | 获准有损转换后使用 `-AllowAacEncode`，否则停止 |
| 音轨无效 | 用 `ffprobe -v error -show_streams 'D:\Videos\movie.mkv'` 检查并选择有效序号 |
| 输出冲突 | 改用新目录，不自动删除现有字幕 |
| 输出锁被占用 | 等待原任务结束，或停止明确指定的任务 |
| SRT 为空 | 查看清单状态及音频，可能是静音或漏识 |
| CPU 占用过高 | 降低 `-Threads`；耗时取决于设备和内容 |
| 时间或文字错误 | 对照视频检查 ASR JSON 和 SRT |

脚本不会删除广告／预告、剪辑视频或音频，也不会翻译。模型与编码器上游资料见
[SenseVoice](https://github.com/FunAudioLLM/SenseVoice)、
[Whisper](https://github.com/openai/whisper)、
[sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) 和
[FFmpeg](https://ffmpeg.org/ffmpeg.html)。
