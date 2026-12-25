$tokens = $null
$parseErrors = $null
$scriptPath = Join-Path $PSScriptRoot 'Test-PSPing.ps1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$tokens, [ref]$parseErrors)
if ($parseErrors.Count) { throw ($parseErrors | Out-String) }
foreach ($name in @('ConvertTo-PSPingResult', 'ConvertTo-PSPingCsvField')) {
    $function = $ast.Find({
        param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name
    }, $false)
    Invoke-Expression $function.Extent.Text
}

Describe 'PSPing results' {
    $target = '10.172.8.38'
    $port = '3389'

    It 'normalizes native UTF-16 output and logs only the measured attempt' {
        $output = @(
            'Connecting to 10.172.8.38:3389 (warmup): from 10.0.0.1:50000: 9.99ms'
            'Connecting to 10.172.8.38:3389: from 10.0.0.1:50001: 0.36ms'
            '  Sent = 1, Received = 1, Lost = 0 (0% loss),'
            '  Minimum = 0.36ms, Maximum = 0.36ms, Average = 0.36ms'
        ) | ForEach-Object { ([regex]::Replace($_, '.', "`$0$([char]0)")) }

        $result = ConvertTo-PSPingResult -Output $output -IPAddress $target -Port $port
        $result.Result | Should Be 'SUCCESS'
        $result.Message | Should Be 'Connecting to 10.172.8.38:3389: from 10.0.0.1:50001: 0.36ms'
        $result.LatencyMs | Should Be '0.36'
    }

    It 'parses a zero latency and a decimal comma without using the source port' {
        $output = @(
            'Connecting to 10.172.8.38:3389: from 10.0.0.1:50001: 0ms'
            '  Sent = 1, Received = 1, Lost = 0 (0% loss),'
        )
        (ConvertTo-PSPingResult -Output $output -IPAddress $target -Port $port).LatencyMs | Should Be '0'

        $output[0] = 'Connected to 10.172.8.38:3389: time=12,75ms'
        (ConvertTo-PSPingResult -Output $output -IPAddress $target -Port $port).LatencyMs | Should Be '12.75'
    }

    It 'falls back to the average for a successful attempt without a connection measurement' {
        $output = @(
            '  Sent = 1, Received = 1, Lost = 0 (0% loss),'
            '  Minimum = 2.40ms, Maximum = 2.40ms, Average = 2.40ms'
        )
        $result = ConvertTo-PSPingResult -Output $output -IPAddress $target -Port $port
        $result.Result | Should Be 'SUCCESS'
        $result.LatencyMs | Should Be '2.40'
    }

    It 'reports failure and does not log the zero from failure statistics' {
        $errorRecord = try { Write-Error 'The remote computer refused the network connection.' -ErrorAction Stop } catch { $_ }
        $output = @(
            'Connecting to 10.172.8.38:3389 (warmup): from 0.0.0.0:50000:'
            $errorRecord
            'Connecting to 10.172.8.38:3389: from 0.0.0.0:50001:'
            '  Sent = 1, Received = 0, Lost = 1 (100% loss),'
            '  Minimum = 0.00ms, Maximum = 0.00ms, Average = 0.00ms'
        )
        $result = ConvertTo-PSPingResult -Output $output -IPAddress $target -Port $port
        $result.Result | Should Be 'ERROR'
        $result.LatencyMs | Should Be ''
        $result.Message | Should Be 'Connecting to 10.172.8.38:3389: from 0.0.0.0:50001:; The remote computer refused the network connection.'
    }

    It 'does not misclassify missing statistics as a success' {
        $result = ConvertTo-PSPingResult -Output @() -IPAddress $target -Port $port
        $result.Result | Should Be 'ERROR'
        $result.LatencyMs | Should Be ''
        $result.Message | Should Be 'PSPing did not return TCP connection statistics.'
    }

    It 'escapes messages without changing the CSV field count' {
        ConvertTo-PSPingCsvField 'Connecting to 10.172.8.38:3389: 0ms' | Should Be 'Connecting to 10.172.8.38:3389: 0ms'
        ConvertTo-PSPingCsvField 'error, "details"' | Should Be '"error, ""details"""'
    }

    It 'writes the latency as its own CSV column without moving the existing columns' {
        $logs = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
        New-Item -ItemType Directory -Path $logs | Out-Null
        $binary = if ($env:PROCESSOR_ARCHITECTURE -match 'AMD64') { 'psping64.exe' } else { 'psping.exe' }
        New-Item -ItemType File -Path (Join-Path $logs $binary) | Out-Null
        try {
            Mock Invoke-Expression {
                @(
                    'Connecting to 10.172.8.38:3389 (warmup): from 10.0.0.1:50000: 9.99ms'
                    'Connecting to 10.172.8.38:3389: from 10.0.0.1:50001: 0.36ms'
                    '  Sent = 1, Received = 1, Lost = 0 (0% loss),'
                )
            }
            Mock Start-Sleep { throw 'end of test iteration' }
            try { & $scriptPath -IPAddress $target -Port $port -Interval 60 -logpath $logs } catch {
                if ($_.Exception.Message -notmatch 'end of test iteration') { throw }
            }

            $log = Get-ChildItem $logs -Filter '*_PSPING_*.log'
            $rows = @(Get-Content $log.FullName | ConvertFrom-Csv)
            $rows.Count | Should Be 1
            $rows[0].RESULT | Should Be 'SUCCESS'
            $rows[0].DestIP | Should Be $target
            $rows[0].DestPort | Should Be $port
            $rows[0].Message | Should Be 'Connecting to 10.172.8.38:3389: from 10.0.0.1:50001: 0.36ms'
            $rows[0].FailCount | Should Be '0'
            $rows[0].HOSTNAME | Should Be $env:COMPUTERNAME
            $rows[0].LatencyMs | Should Be '0.36'
            (Get-Content $log.FullName -TotalCount 1) | Should Be 'TIMESTAMP,RESULT,DestIP,DestPort,Message,FailCount,HOSTNAME,LatencyMs'
        }
        finally {
            Remove-Item $logs -Recurse -Force
        }
    }
}
