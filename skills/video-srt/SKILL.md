---
name: video-srt
description: 使用本地 SenseVoice 或多语言 Whisper 为视频生成同名 SRT 字幕，支持批量处理及可选 Intel／AMD 加速。支持中、英、日、韩、粤、法、德、西、葡、意语。用于视频转字幕、本地 ASR 或批量转录。
---

# 视频字幕

使用本地脚本识别音频并生成字幕，不让 LLM 分段转写。原视频不修改，
媒体不会上传。

## 工作流程

1. 确认视频、输出目录和口语。默认输出到 `D:\ai\.runtime\output`，
   不放在原视频旁。已知语言时明确指定；否则使用 `auto`。
2. 运行 `scripts\Invoke-VideoSrt.ps1`。PowerShell 7 推荐，也支持 5.1。
   只有用户授权安装／下载时才加 `-InstallMissing`。准备流程委托给
   `model-prepare`，缺少模型时不会未经授权下载。
3. 当 `$env:COMPUTERNAME -eq 'DESKTOP-T5820'` 时，默认使用已验证的 CPU
   快速模式：`-Device cpu -Threads 4`，CPU SenseVoice 内部 `batch=3`，
   自动使用 1800 秒分块，不选择 NVIDIA GPU。批量输入应在一次
   `Invoke-VideoSrt.ps1` 调用中处理，以复用同一个模型实例；不要逐文件重启入口。
   其他主机保持 CPU `batch=4` 和 300 秒自动分块，除非该主机另有实测配置。
   SenseVoice 支持中、英、日、韩、粤语；法、德、西、葡、意语自动选择
   Whisper small。`-Language auto` 默认仍走 SenseVoice；需要广泛语言识别时
   指定 `-Backend whisper -Language auto`。
4. SenseVoice 可选 `-Device npu`、`intel-gpu`、`amd-gpu` 或 `nvidia-gpu`。
   NVIDIA 和 AMD 使用 DirectML。加速器不可用时会报错，
   不静默回退 CPU；Whisper 不支持这些加速选项。加速不保证更快。
5. 中断后确认旧进程已结束，再运行相同命令续跑。检查退出码、清单、SRT 和警告；
   空字幕须结合 `no_speech` 判断，不能当作识别成功。

音频临时文件默认写入 `D:\Downloads\Transfer\m4a`，每次运行使用独立子目录。
字幕和相关结果完成后，程序会删除本次导出的 M4A；发生错误或中断时也会清理。
因此重跑时会重新提取音频，但仍可复用已完成的识别分块。不会删除该目录中的其他文件。
可用 `-TempAudioDirectory` 更改临时目录。

更新选中的 ASR 模型可用 `-UpdateModels`，只更新模型文件，不升级依赖；
下载仍须通过 `model-prepare` 清单中的 SHA-256 校验。

## 常用命令

单个视频：

```powershell
pwsh -NoProfile -File .\scripts\Invoke-VideoSrt.ps1 `
  -InputPath 'D:\Videos\episode.mkv' -Language zh
```

批量递归：

```powershell
pwsh -NoProfile -File .\scripts\Invoke-VideoSrt.ps1 `
  -InputPath 'D:\Videos\Series' -Recurse -Language zh
```

法语自动使用 Whisper：

```powershell
pwsh -NoProfile -File .\scripts\Invoke-VideoSrt.ps1 `
  -InputPath 'D:\Videos\french.mkv' -Language fr
```

授权安装缺少组件时，加 `-InstallMissing`；更新模型时加 `-UpdateModels`。
更多参数和故障排除见[使用说明](references/usage.md)。

## 必须遵守

- 保留原视频和现有字幕；不得覆盖无关文件。AAC／ALAC 音频可直接提取；
  其他编码只有在用户允许有损转换后才用 `-AllowAacEncode` 转为 AAC。
- 默认使用第一条音轨。先确认音轨顺序，不混用解说、配音或其他语言。
- SRT 使用原视频播放时间，保留静音和间隔；不得拼接语音来伪造时间轴。
- 音乐检测仅是粗略判断，音乐与对白可能重叠；不得据此删除内容。
- 不执行广告分类、剪辑、翻译、说话人识别或剧情分析。用户另行要求剪切建议时，
  才应用下方规则；不修改完整 SRT、原视频或编码队列。
- ASR 可能误识人名、歌词、口音、重叠或嘈杂语音。识别结果不是人工校对，
  估算字幕分句也不是逐词对齐。静音文件须明确报告。
- 不上传媒体。安装时的网络仅用于获授权的软件和公开模型下载。

## 剪切建议报告

仅在用户要求剪切建议或截图报告时适用；不重新识别、不自动剪辑。

- 报告交付 UTF-8 HTML，含按集说明、参数表、导航和实际嵌入的截图／联系图。
  页面须离线可读；图片缺失要明确标出。
- 当主机名为 `DESKTOP-T5820` 时，剪切报告抽帧使用已实测的 NVIDIA NVDEC：
  `-hwaccel cuda -hwaccel_output_format cuda`，进入普通筛选器前显式
  `hwdownload,format=nv12`。按剧集分组，最多并行 2 个 worker；每个 worker 内
  串行处理同一剧集，不并行依赖前一轮判断的粗筛与精筛。使用输入级快速定位，
  将 `-ss` 放在 `-i` 之前。
- 本机固定负载中，NVDEC 2-worker 平均 `220.755` 秒，CPU 单 worker 为
  `356.737` 秒，CPU 最快的 3-worker 为约 `277.771` 秒；NVDEC 在 2-worker
  已约 99% 饱和。不得提高到 3–5 个 NVDEC worker。NVDEC 不可用时使用
  CPU 3-worker 和 FFmpeg 自动线程；手动限制每 worker 为 2–3 线程更慢。
  硬件、驱动或 FFmpeg 版本变化后须重新基准测试。
- 抽帧保持“约10秒粗筛 → 1–2秒缩小范围 → 0.25秒边界确认”；并发只用于同一轮
  中彼此独立的剧集。NVDEC 烟雾测试必须生成非空图片；失败不能当作空画面证据。
- 所有时间同时显示秒数和 `hh:mm:ss.sss`，如 `99.400 秒（00:01:39.400）`。
  区间端点分别换算；按毫秒四舍五入并正确进位，小时不得 24 小时回绕。
  计算保留原始精度，不因显示格式改变参数。
- 标明原视频／中间文件时间轴、时间点／时长、保留／删除区间及步骤依赖。
  `-revert` 的 `lastsecs` 是保留尾段时长，须另列实际删除区间。
- 交付前检查时间一致、图片可见、页面可离线打开，并说明 ASR 时间为近似值、
  未复核边界和未执行的编码操作。回复提供 HTML 路径，时间也用双格式。

## 片头规则

仅用户要求剪切建议时适用，不修改字幕、视频或编码队列。

- 先抽帧确认片名／集数卡；“开头五秒”可能是许可证或出品标。
  按集定位无广告、可读画面，不套用旧时间点。常驻台标不是广告。
- 片名卡带广告、扫码或冠名口播时不保留；若单一连续剪切会带入卡片间广告，
  放弃该卡片，除非用户明确要求分段剪辑。不得为保留卡片删除之前的冷开场／剧情。
- 报告说明所留卡片或放弃原因；边界不确定时标注待复核。
  去广告规则优先于剧集提前量。

## 剧集专属剪切规则

仅在用户要求分析剪切点、尾删时长或报告时适用。

- **《遮天》《吞噬星空》**：保留片尾知识、问答、科普及设定资料卡；
  删除广告、商品／游戏推广、扫码和关注引导。结合画面、字幕和 ASR 核实边界；
  保留完整问答及无对白资料卡展示时间，不确定时标注待复核。
  `lastsecs = 原视频总时长 - 最后保留内容终点`；若保留至片尾则为 `0`。
  广告夹在保留内容间时列出分段区间，说明单纯首尾剪切无法完成。
- **《兰香如故》**：先按通用规则确定无广告正片起点，再仅一次提前 5 秒：
  `startsecs = max(0, 原起点 - 5)`。同时报告原起点和最终起点，核实是否包含集数牌。
  若提前会带入广告或集数牌本身含广告，则不保留该牌、不强制提前。
  更新建议时不得重复减 5 秒；不改变 `lastsecs`。

参数、输出、验证和模型支持见[使用说明](references/usage.md)。
