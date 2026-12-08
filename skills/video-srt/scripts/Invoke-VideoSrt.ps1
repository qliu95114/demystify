#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$InputPath,
    [string]$OutputDirectory,
    [ValidateSet('auto', 'zh', 'en', 'ja', 'ko', 'yue', 'fr', 'de', 'es', 'pt', 'it')]
    [string]$Language = 'auto',
    [ValidateSet('auto', 'sensevoice', 'whisper')]
    [string]$Backend = 'auto',
    [ValidateSet('cpu', 'npu', 'intel-gpu', 'amd-gpu', 'nvidia-gpu')]
    [string]$Device = 'cpu',
    [ValidateRange(-1, 16)]
    [int]$GpuDeviceId = -1,
    [ValidateRange(1, 32)]
    [int]$Threads = 4,
    [ValidateRange(0, 100)]
    [int]$AudioStream = 0,
    [ValidateRange(0, 1800)]
    [int]$ChunkSeconds = 0,
    [switch]$Recurse,
    [switch]$InstallMissing,
    [switch]$UpdateModels,
    [switch]$AllowAacEncode,
    [switch]$SkipMusic,
    [switch]$Force,
    [string]$PythonPath,
    [string]$ModelSourceDir,
    [string]$RuntimeDir,
    [ValidateNotNullOrEmpty()]
    [string]$TempAudioDirectory = 'D:\Downloads\Transfer\m4a'
)

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [Console]::OutputEncoding
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$Language = $Language.ToLowerInvariant()
$Backend = $Backend.ToLowerInvariant()
$Device = $Device.ToLowerInvariant()
$isDesktopT5820 = $env:COMPUTERNAME -ieq 'DESKTOP-T5820'
if ($ChunkSeconds -eq 0) {
    $ChunkSeconds = if ($Device -eq 'cpu' -and $isDesktopT5820) {
        1800
    } elseif ($Device -in @('amd-gpu', 'nvidia-gpu')) {
        900
    } else {
        300
    }
}
if (-not $RuntimeDir) {
    $RuntimeDir = 'D:\ai\.runtime'
}
if (-not $OutputDirectory) {
    $OutputDirectory = Join-Path $RuntimeDir 'output'
}

if (-not (Test-Path -LiteralPath $InputPath)) { throw "Input not found: $InputPath" }
$setupArguments = @{
    InstallMissing = $InstallMissing
    UpdateModels = $UpdateModels
    RuntimeDir = $RuntimeDir
    SkipMusic = $SkipMusic
    Backend = $Backend
    Language = $Language
    Device = $Device
    GpuDeviceId = $GpuDeviceId
}
if ($PythonPath) { $setupArguments.PythonPath = $PythonPath }
if ($ModelSourceDir) { $setupArguments.ModelSourceDir = $ModelSourceDir }
$tools = & (Join-Path $PSScriptRoot 'Setup-VideoSrt.ps1') @setupArguments
$workerArguments = @(
    (Join-Path $PSScriptRoot 'transcribe.py'),
    '--input', [IO.Path]::GetFullPath($InputPath),
    '--output-dir', [IO.Path]::GetFullPath($OutputDirectory),
    '--temp-audio-dir', [IO.Path]::GetFullPath($TempAudioDirectory),
    '--model-dir', $tools.Models,
    '--ffmpeg', $tools.FFmpeg,
    '--ffprobe', $tools.FFprobe,
    '--language', $Language,
    '--backend', $tools.Backend,
    '--device', $Device,
    '--gpu-device-id', "$($tools.AcceleratorId)",
    '--accelerator-name', "$($tools.AcceleratorName)",
    '--threads', "$Threads",
    '--audio-stream', "$AudioStream",
    '--chunk-seconds', "$ChunkSeconds"
)
if ($Recurse) { $workerArguments += '--recurse' }
if ($AllowAacEncode) { $workerArguments += '--allow-aac-encode' }
if ($SkipMusic) { $workerArguments += '--skip-music' }
if ($Force) { $workerArguments += '--force' }
& $tools.Python @workerArguments
if ($LASTEXITCODE -ne 0) { throw "video-srt failed (exit $LASTEXITCODE). Fix the reported input/environment issue and rerun the same command to resume." }
