# 视频字幕脚本

使用本地模型将视频转为同名 SRT。支持 SenseVoice、Whisper、VAD 和音乐检测；
SenseVoice 可选 Intel NPU／GPU 或 AMD GPU。原视频不修改，媒体不上传。

## 快速开始

PowerShell 进入本目录：

```powershell
Set-Location 'D:\source_git\demystify\skills\video-srt\scripts'
```

转录单个视频：

```powershell
pwsh -NoProfile -File .\Invoke-VideoSrt.ps1 `
  -InputPath 'D:\Videos\episode.mkv' -Language zh
```

用户授权安装缺少的依赖和模型时，添加 `-InstallMissing`。PowerShell 7 推荐；
也支持 Windows PowerShell 5.1。路径含空格、方括号或非英文字符时请加引号；
续行符 `` ` `` 必须是行末最后一个字符。

默认输出到 `D:\ai\.runtime\output`，与脚本目录、当前终端目录和原视频分开。
提取的 M4A 临时存放在 `D:\Downloads\Transfer\m4a`，每次运行使用独立子目录，
退出时自动清理；失败或中断也会删除临时 M4A。重跑会重新提取音频，但可复用已完成分块。
可用 `-TempAudioDirectory` 指定其他临时目录。

## 环境与模型

需要 Windows x64、PowerShell 5.1 或 7、CPython 3.11–3.14 x64、FFmpeg 和 FFprobe。
依赖、模型及输出默认位于 `D:\ai\.runtime`，模型文件使用 SHA-256 校验。
已准备的环境可离线运行。

单独检查或准备环境，不处理视频：

```powershell
pwsh -NoProfile -File 'D:\source_git\demystify\skills\model-prepare\scripts\Setup-ModelPrepare.ps1' `
  -InstallMissing
```

模型下载和验证由 `model-prepare` 管理。更新所选模型可加 `-UpdateModels`；
该选项不更新 Python 包。使用 `-ModelSourceDir` 可导入已校验的 ASR 模型。

## 常用示例

指定输出目录：

```powershell
pwsh -NoProfile -File .\Invoke-VideoSrt.ps1 `
  -InputPath 'D:\Videos\episode.mkv' -OutputDirectory 'D:\Subtitles' -Language zh
```

递归处理目录并保留子目录结构：

```powershell
pwsh -NoProfile -File .\Invoke-VideoSrt.ps1 `
  -InputPath 'D:\Videos\Series' -OutputDirectory 'D:\Subtitles\Series' `
  -Recurse -Language zh
```

指定第二条音轨：

```powershell
pwsh -NoProfile -File .\Invoke-VideoSrt.ps1 `
  -InputPath 'D:\Videos\movie.mkv' -AudioStream 1 -Language zh
```

支持 `.mkv`、`.mp4`、`.mov`、`.avi`、`.webm`、`.m4v`、`.ts`、`.m2ts`、
`.wmv`、`.flv`、`.mpeg` 和 `.mpg`；不接受单独的 M4A 输入。
音轨序号从 0 开始，仅统计音轨。

支持 `auto`、`zh`、`en`、`ja`、`ko`、`yue`、`fr`、`de`、`es`、`pt`、`it`。
法、德、西、葡、意语会自动使用多语言 Whisper small INT8；其压缩包约 639 MB。
单独 `-Language auto` 仍使用五语种 SenseVoice；要扩大自动识别范围，指定
`-Backend whisper -Language auto`。粤语请使用 SenseVoice；此 Whisper 检查点不含 `yue`。

## 音频转换

AAC／ALAC 可直接提取。AC-3、PCM、Opus 等格式默认不转码；用户授权有损转换后，
可使用 `-AllowAacEncode`，转换为 192 kbps AAC。原视频不会转码。

## 加速器

SenseVoice 可选 Intel NPU、Intel GPU 或 AMD GPU。需可用驱动；仅在授权并指定设备后
安装对应依赖。Whisper 不支持本加速流程。加速器不可用时会报错，不会静默回退 CPU；
音频特征、CTC、VAD 和音乐检测仍运行于 CPU。

```powershell
pwsh -NoProfile -File .\Invoke-VideoSrt.ps1 `
  -InputPath 'D:\Videos\episode.mkv' -Language zh -Device npu -InstallMissing
```

GPU 可用 `-Device intel-gpu` 或 `-Device amd-gpu`，多显卡时可用 `-GpuDeviceId` 指定。
首次编译可能需数分钟，且加速不保证更快。性能测试需使用新输出目录；
缓存字幕和断点复用不算推理。细节见[加速与计时说明](../references/usage.md#加速与计时)。

## 参数速查

| 参数 | 默认值 | 说明 |
|---|---|---|
| `-InputPath` | 必填 | 视频文件或目录 |
| `-OutputDirectory` | `<RuntimeDir>\output` | 输出目录 |
| `-Language` | `auto` | 语言代码或自动识别 |
| `-Backend` | `auto` | `auto`、`sensevoice`、`whisper` |
| `-Device` | `cpu` | `cpu`、`npu`、`intel-gpu`、`amd-gpu` |
| `-GpuDeviceId` | `-1` | 自动选择或指定显卡序号 |
| `-AudioStream` | `0` | 音轨序号 |
| `-Threads` | `4` | CPU 线程数 |
| `-ChunkSeconds` | `300` | 分块秒数 |
| `-Recurse` | 关闭 | 递归子目录 |
| `-InstallMissing` | 关闭 | 允许安装／下载 |
| `-UpdateModels` | 关闭 | 更新所选模型 |
| `-AllowAacEncode` | 关闭 | 允许有损 AAC 转码 |
| `-SkipMusic` | 关闭 | 跳过音乐检测和辅助漏语音恢复 |
| `-Force` | 关闭 | 允许替换校验匹配的旧产物 |
| `-PythonPath` | 自动检测 | Python 解释器路径 |
| `-ModelSourceDir` | 无 | 已有模型目录 |
| `-RuntimeDir` | `D:\ai\.runtime` | 环境和模型目录 |
| `-TempAudioDirectory` | `D:\Downloads\Transfer\m4a` | 临时 M4A 目录，运行结束后清理 |

`Setup-VideoSrt.ps1` 用于检查／准备环境；其参数不包含视频输入、输出、音轨或批处理选项。
完整参数、输出结构、续跑和故障排除见[使用说明](../references/usage.md)。
