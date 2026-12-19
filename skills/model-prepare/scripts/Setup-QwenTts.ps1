#requires -Version 5.1
[CmdletBinding()]
param(
    [switch]$InstallMissing,
    [switch]$UpdateModels,
    [string]$RuntimeDir = 'D:\ai\.runtime',
    [string]$PythonPath,
    [ValidateSet('auto', 'customvoice', 'customvoice-0.6b', 'voicedesign', 'base')]
    [string]$Model = 'auto'
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

if ($env:OS -ne 'Windows_NT' -or -not [Environment]::Is64BitOperatingSystem) {
    throw 'Qwen3-TTS setup supports 64-bit Windows.'
}

function Test-Python312 {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $false }
    & $Path -c "import platform,struct,sys; sys.exit(0 if sys.version_info[:2] == (3,12) and struct.calcsize('P') == 8 and platform.machine().lower() in ('amd64','x86_64') else 1)" | Out-Null
    return $LASTEXITCODE -eq 0
}

function Find-Python312 {
    param([string]$ExplicitPath)
    if ($ExplicitPath) {
        $command = Get-Command $ExplicitPath -ErrorAction Stop
        if (Test-Python312 $command.Source) { return $command.Source }
        throw 'Qwen3-TTS requires CPython 3.12 x64, matching the verified local CPU setup.'
    }

    $known = Join-Path $env:LOCALAPPDATA 'Programs\Python\Python312\python.exe'
    if (Test-Python312 $known) { return $known }
    $launcher = Get-Command py.exe -ErrorAction SilentlyContinue
    if ($launcher) {
        $candidate = @(& $launcher.Source -3.12 -c 'import sys; print(sys.executable)')
        if ($LASTEXITCODE -eq 0 -and $candidate.Count -gt 0 -and (Test-Python312 $candidate[-1])) {
            return [string]$candidate[-1]
        }
    }
    return $null
}

$RuntimeDir = [IO.Path]::GetFullPath($RuntimeDir)
$venv = Join-Path $RuntimeDir 'qwen-cpu-env'
$venvPython = Join-Path $venv 'Scripts\python.exe'
if (Test-Path -LiteralPath $venvPython) {
    if (-not (Test-Python312 $venvPython)) {
        throw "Existing Qwen3-TTS environment is not CPython 3.12 x64: $venvPython"
    }
    $python = $venvPython
} else {
    if (-not $InstallMissing) { throw 'Qwen3-TTS environment is missing. Rerun with -InstallMissing to create it.' }
    $python = Find-Python312 $PythonPath
    if (-not $python) {
        $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
        if (-not $winget) { throw 'CPython 3.12 x64 is required. Install it or install Microsoft App Installer for winget.' }
        & $winget.Source install --id Python.Python.3.12 --exact --source winget --scope user --silent --accept-package-agreements --accept-source-agreements --disable-interactivity | Out-Host
        if ($LASTEXITCODE -ne 0) { throw "winget could not install Python.Python.3.12 (exit $LASTEXITCODE)." }
        $python = Find-Python312
        if (-not $python) { throw 'Python 3.12 installation finished but no compatible interpreter was found. Reopen PowerShell and retry.' }
    }
    New-Item -ItemType Directory -Path $RuntimeDir -Force | Out-Null
    & $python -m venv $venv | Out-Host
    if ($LASTEXITCODE -ne 0) { throw 'Could not create the isolated Qwen3-TTS Python environment.' }
}

& $venvPython -c "import importlib.metadata as m, torch, torchaudio; expected={'torch':'2.8.0+cpu','torchaudio':'2.8.0+cpu'}; actual={name:m.version(name) for name in expected}; raise SystemExit(0 if actual == expected and torch.version.cuda is None else 1)" *> $null
if ($LASTEXITCODE -ne 0) {
    if (-not $InstallMissing) { throw 'Qwen3-TTS CPU PyTorch dependencies are missing or incompatible. Rerun with -InstallMissing.' }
    & $venvPython -m pip --version | Out-Host
    if ($LASTEXITCODE -ne 0) {
        & $venvPython -m ensurepip | Out-Host
        if ($LASTEXITCODE -ne 0) { throw 'pip is unavailable; repair this Python 3.12 installation.' }
    }
    & $venvPython -m pip install --only-binary=:all: --index-url 'https://download.pytorch.org/whl/cpu' 'torch==2.8.0+cpu' 'torchaudio==2.8.0+cpu' | Out-Host
    if ($LASTEXITCODE -ne 0) { throw 'CPU PyTorch installation failed.' }
}

$packagesReady = $false
& $venvPython -c "import importlib.metadata as m; expected={'qwen-tts':'0.1.1','transformers':'4.57.3','accelerate':'1.12.0','huggingface-hub':'0.36.2'}; actual={name:m.version(name) for name in expected}; raise SystemExit(0 if actual == expected else 1)" *> $null
$packagesReady = $LASTEXITCODE -eq 0
if (-not $packagesReady) {
    if (-not $InstallMissing) { throw 'Qwen3-TTS packages are missing or incompatible. Rerun with -InstallMissing.' }
    & $venvPython -m pip install --only-binary=:all: --requirement (Join-Path $PSScriptRoot 'requirements-qwen-tts.txt') | Out-Host
    if ($LASTEXITCODE -ne 0) { throw 'Qwen3-TTS package installation failed.' }
}

& $venvPython -c "import importlib.metadata as m, torch, torchaudio; expected={'torch':'2.8.0+cpu','torchaudio':'2.8.0+cpu','qwen-tts':'0.1.1','transformers':'4.57.3','accelerate':'1.12.0','huggingface-hub':'0.36.2'}; actual={name:m.version(name) for name in expected}; raise SystemExit(0 if actual == expected and torch.version.cuda is None else 1)" 2>$null
if ($LASTEXITCODE -ne 0) { throw 'Qwen3-TTS environment did not pass its package/version check.' }

$modelArguments = @(
    (Join-Path $PSScriptRoot 'setup_qwen_tts.py'),
    '--runtime-dir', $RuntimeDir,
    '--model', $Model
)
if ($InstallMissing) { $modelArguments += '--download' }
if ($UpdateModels) {
    if ($Model -eq 'auto') {
        $modelArguments += '--update-installed-models'
    } else {
        $modelArguments += '--update-model'
    }
}
& $venvPython @modelArguments
if ($LASTEXITCODE -ne 0) { throw 'Qwen3-TTS model preparation failed.' }
