#requires -Version 5.1
[CmdletBinding()]
param(
    [switch]$InstallMissing,
    [switch]$UpdateModels,
    [string]$PythonPath,
    [string]$ModelSourceDir,
    [string]$RuntimeDir,
    [switch]$SkipMusic,
    [ValidateSet('auto', 'sensevoice', 'whisper')]
    [string]$Backend = 'auto',
    [ValidateSet('cpu', 'npu', 'intel-gpu', 'amd-gpu', 'nvidia-gpu')]
    [string]$Device = 'cpu',
    [ValidateRange(-1, 16)]
    [int]$GpuDeviceId = -1,
    [ValidateSet('auto', 'zh', 'en', 'ja', 'ko', 'yue', 'fr', 'de', 'es', 'pt', 'it')]
    [string]$Language = 'auto'
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Refresh-ToolPath {
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = "$env:Path;$machine;$user"
}

$ffmpeg = Get-Command ffmpeg.exe -ErrorAction SilentlyContinue
$ffprobe = Get-Command ffprobe.exe -ErrorAction SilentlyContinue
if (-not $ffmpeg -or -not $ffprobe) {
    if (-not $InstallMissing) {
        throw 'Missing FFmpeg/FFprobe. Rerun with -InstallMissing, or install Gyan.FFmpeg manually.'
    }
    $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
    if (-not $winget) { throw 'winget is unavailable. Install FFmpeg/FFprobe manually and retry.' }
    & $winget.Source install --id Gyan.FFmpeg --exact --source winget --scope user --silent --accept-package-agreements --accept-source-agreements --disable-interactivity | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "winget could not install Gyan.FFmpeg (exit $LASTEXITCODE)." }
    Refresh-ToolPath
    $ffmpeg = Get-Command ffmpeg.exe -ErrorAction SilentlyContinue
    $ffprobe = Get-Command ffprobe.exe -ErrorAction SilentlyContinue
    if (-not $ffmpeg -or -not $ffprobe) { throw 'FFmpeg/FFprobe not found after installation. Reopen PowerShell and retry.' }
}
foreach ($tool in @($ffmpeg, $ffprobe)) {
    & $tool.Source -version | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "$($tool.Name) failed its executable check." }
}

$skillsDirectory = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$prepare = Join-Path $skillsDirectory 'model-prepare\scripts\Setup-ModelPrepare.ps1'
$prepareArguments = @{
    InstallMissing = $InstallMissing
    UpdateModels = $UpdateModels
    RuntimeDir = $RuntimeDir
    SkipMusic = $SkipMusic
    Backend = $Backend
    Language = $Language
    Device = $Device
    GpuDeviceId = $GpuDeviceId
}
if ($PythonPath) { $prepareArguments.PythonPath = $PythonPath }
if ($ModelSourceDir) { $prepareArguments.ModelSourceDir = $ModelSourceDir }
$runtime = & $prepare @prepareArguments
if (-not $runtime) { throw 'Model preparation did not return runtime details.' }

[pscustomobject]@{
    Python = $runtime.Python
    FFmpeg = $ffmpeg.Source
    FFprobe = $ffprobe.Source
    Models = $runtime.Models
    Runtime = $runtime.Runtime
    Backend = $runtime.Backend
    AcceleratorId = $runtime.AcceleratorId
    AcceleratorName = $runtime.AcceleratorName
}
