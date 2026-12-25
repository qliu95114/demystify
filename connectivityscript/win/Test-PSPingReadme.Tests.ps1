$readmePath = Join-Path (Split-Path $PSScriptRoot -Parent) 'README.md'
$samples = @(Get-Content $readmePath | Where-Object {
    $_ -match '^(powershell\.exe -NoProfile -Command|\$log=|psping\.exe)' -and $_ -match 'psping\.exe'
})

function Get-ReadmePSPingOutput {
    [string][char]0
    ([char]0 + 'Connecting to 127.0.0.1:135: from 127.0.0.1:50001: 0.36ms' + [char]0)
    ([char]0 + 'Sent = 1, Received = 1, Lost = 0 (0% loss)' + [char]0)
}

function Get-ReadmePSPingCommand {
    param ([string]$Sample, [string]$Directory)

    if ($Sample.StartsWith('powershell.exe')) {
        $Sample = $Sample.Substring($Sample.IndexOf('"') + 1)
        $Sample = $Sample.Substring(0, $Sample.Length - 1)
    }
    $Sample = $Sample.Replace('Join-Path $env:TEMP', "Join-Path '$Directory'")
    $Sample = $Sample -replace 'psping\.exe .*? 2>&1', 'Get-ReadmePSPingOutput 2>&1'
    [scriptblock]::Create($Sample)
}

Describe 'README PSPing logging' {
    It 'finds all six one-line examples' {
        $samples.Count | Should Be 6
    }

    It 'rotates mixed UTF-16/UTF-8 logs and writes only clean UTF-8 for every logging example' {
        foreach ($index in @(0, 1, 2, 4, 5)) {
            $dir = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
            New-Item -ItemType Directory -Path $dir | Out-Null
            try {
                $log = Join-Path $dir ($env:COMPUTERNAME + '_psping.log')
                [IO.File]::WriteAllText($log, 'old UTF-16 data', [Text.Encoding]::Unicode)
                [IO.File]::AppendAllText($log, 'old UTF-8 data')
                $oldBytes = [IO.File]::ReadAllBytes($log)
                $command = Get-ReadmePSPingCommand $samples[$index] $dir
                & $command | Out-Null

                $backup = @(Get-ChildItem $dir -Filter '*.old-*')
                $backup.Count | Should Be 1
                [Convert]::ToBase64String([IO.File]::ReadAllBytes($backup[0].FullName)) | Should Be ([Convert]::ToBase64String($oldBytes))
                $bytes = [IO.File]::ReadAllBytes($log)
                ($bytes -contains 0) | Should Be $false
                $bytes[0] | Should Not Be 239
                $text = [IO.File]::ReadAllText($log)
                $text | Should Match 'Connecting to 127\.0\.0\.1:135: from 127\.0\.0\.1:50001: 0\.36ms'
                $text | Should Not Match 'old data|old UTF'
                if ($index -eq 1) { $text | Should Match ([regex]::Escape([TimeZoneInfo]::Local.Id)) }
            }
            finally {
                Get-ChildItem $dir -File | Remove-Item -Force
                Remove-Item $dir
            }
        }
    }

    It 'appends to a clean log without rotating or adding a BOM' {
        $dir = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
        New-Item -ItemType Directory -Path $dir | Out-Null
        try {
            $log = Join-Path $dir ($env:COMPUTERNAME + '_psping.log')
            [IO.File]::AppendAllText($log, 'existing clean log')
            $command = Get-ReadmePSPingCommand $samples[2] $dir
            & $command | Out-Null

            @(Get-ChildItem $dir -Filter '*.old-*').Count | Should Be 0
            $bytes = [IO.File]::ReadAllBytes($log)
            ($bytes -contains 0) | Should Be $false
            $bytes[0] | Should Not Be 239
            [IO.File]::ReadAllText($log) | Should Match 'existing clean log.*Connecting to'
        }
        finally {
            Get-ChildItem $dir -File | Remove-Item -Force
            Remove-Item $dir
        }
    }

    It 'keeps console-only output clean without creating a log' {
        $dir = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
        New-Item -ItemType Directory -Path $dir | Out-Null
        try {
            $command = Get-ReadmePSPingCommand $samples[3] $dir
            $output = (& $command | Out-String)
            $output | Should Match 'Connecting to 127\.0\.0\.1:135: from 127\.0\.0\.1:50001: 0\.36ms'
            $output.Contains([char]0) | Should Be $false
            @(Get-ChildItem $dir -File).Count | Should Be 0
        }
        finally {
            Remove-Item $dir
        }
    }
}
