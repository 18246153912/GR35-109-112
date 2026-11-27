[CmdletBinding()]
param(
    [switch]$AsJson,
    [int]$CommandTimeoutMs = 5000
)

# 仅检查现状，不安装组件、不修改防火墙、不创建端口映射。
$ErrorActionPreference = 'Stop'
$script:Checks = @()

function Add-Check {
    param(
        [string]$Name,
        [ValidateSet('OK', 'WARN', 'FAIL', 'INFO')][string]$Status,
        [string]$Details
    )
    $script:Checks += [pscustomobject]@{
        Name = $Name
        Status = $Status
        Details = $Details
    }
}

function Find-Executable {
    param([string]$Name, [string[]]$Candidates)

    $command = Get-Command $Name -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }
    foreach ($candidate in $Candidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) {
            return $candidate
        }
    }
    return $null
}

function Invoke-External {
    param([string]$FilePath, [string]$Arguments, [int]$TimeoutMs)

    $startInfo = New-Object System.Diagnostics.ProcessStartInfo
    $startInfo.FileName = $FilePath
    $startInfo.Arguments = $Arguments
    $startInfo.UseShellExecute = $false
    $startInfo.CreateNoWindow = $true
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $startInfo
    try {
        [void]$process.Start()
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit($TimeoutMs)) {
            try { $process.Kill() } catch { }
            $process.WaitForExit()
            return [pscustomobject]@{ TimedOut = $true; ExitCode = -1; StdOut = ''; StdErr = 'command timed out' }
        }
        return [pscustomobject]@{
            TimedOut = $false
            ExitCode = $process.ExitCode
            StdOut = $stdout.Result.Trim()
            StdErr = $stderr.Result.Trim()
        }
    }
    finally {
        $process.Dispose()
    }
}

function Test-LocalTcpPort {
    param([int]$Port, [int]$TimeoutMs = 1200)
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $async = $client.BeginConnect('127.0.0.1', $Port, $null, $null)
        if (-not $async.AsyncWaitHandle.WaitOne($TimeoutMs)) { return $false }
        $client.EndConnect($async)
        return $true
    }
    catch { return $false }
    finally { $client.Close() }
}

function Test-TailscaleIPv4 {
    param([string]$Address)
    return $Address -match '^100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\.'
}

if ($env:OS -ne 'Windows_NT') {
    Add-Check 'Windows' 'FAIL' 'This diagnostic is intended for the Windows 10/11 streaming host.'
}
else {
    $os = Get-CimInstance Win32_OperatingSystem
    Add-Check 'Windows' 'OK' ("{0}; version {1}" -f $os.Caption, $os.Version)
}

$sunshineExe = Find-Executable 'sunshine.exe' @(
    (Join-Path $env:ProgramFiles 'Sunshine\sunshine.exe'),
    (Join-Path $env:LOCALAPPDATA 'Sunshine\sunshine.exe')
)
$sunshineServices = @(Get-Service -Name 'Sunshine', 'sunshinesvc' -ErrorAction SilentlyContinue)
$runningSunshineServices = @($sunshineServices | Where-Object { $_.Status -eq 'Running' })
$sunshineProcesses = @(Get-Process -Name 'sunshine', 'sunshinesvc' -ErrorAction SilentlyContinue)

if ($runningSunshineServices.Count -gt 0) {
    Add-Check 'Sunshine service' 'OK' (($runningSunshineServices | ForEach-Object { $_.Name }) -join ', ')
}
elseif ($sunshineProcesses.Count -gt 0) {
    Add-Check 'Sunshine process' 'OK' 'Sunshine is running without a detected running service.'
}
elseif ($sunshineServices.Count -gt 0) {
    Add-Check 'Sunshine service' 'FAIL' 'Installed service exists but is not running.'
}
elseif ($sunshineExe) {
    Add-Check 'Sunshine process' 'FAIL' "Installed at $sunshineExe but no running process was detected."
}
else {
    Add-Check 'Sunshine' 'FAIL' 'Sunshine was not detected. Install it from the official LizardByte release.'
}

if (Test-LocalTcpPort 47990) {
    Add-Check 'Sunshine web UI' 'OK' 'Local TCP 127.0.0.1:47990 is reachable.'
}
else {
    Add-Check 'Sunshine web UI' 'WARN' 'Local TCP 47990 is not reachable; pairing/configuration may be unavailable.'
}

$tailscaleExe = Find-Executable 'tailscale.exe' @(
    (Join-Path $env:ProgramFiles 'Tailscale\tailscale.exe'),
    (Join-Path ${env:ProgramFiles(x86)} 'Tailscale\tailscale.exe'),
    (Join-Path $env:LOCALAPPDATA 'Tailscale\tailscale.exe')
)
$tailscaleService = Get-Service -Name 'Tailscale' -ErrorAction SilentlyContinue
if ($tailscaleService -and $tailscaleService.Status -eq 'Running') {
    Add-Check 'Tailscale service' 'OK' 'Tailscale Windows service is running.'
}
elseif ($tailscaleService) {
    Add-Check 'Tailscale service' 'FAIL' 'Tailscale service exists but is not running.'
}
else {
    Add-Check 'Tailscale service' 'FAIL' 'Tailscale service was not detected.'
}

$tailscaleIPv4 = $null
if ($tailscaleExe) {
    try {
        $statusResult = Invoke-External $tailscaleExe 'status --json' $CommandTimeoutMs
        if (-not $statusResult.TimedOut -and $statusResult.ExitCode -eq 0) {
            $tailscaleStatus = $statusResult.StdOut | ConvertFrom-Json
            $addresses = @($tailscaleStatus.Self.TailscaleIPs)
            $tailscaleIPv4 = $addresses | Where-Object { Test-TailscaleIPv4 $_ } | Select-Object -First 1
            if ($tailscaleStatus.BackendState -eq 'Running' -and $tailscaleIPv4) {
                Add-Check 'Tailscale identity' 'OK' "Virtual IPv4: $tailscaleIPv4"
            }
            else {
                Add-Check 'Tailscale identity' 'FAIL' "BackendState=$($tailscaleStatus.BackendState); no usable 100.64.0.0/10 address was returned."
            }
        }
        else {
            Add-Check 'Tailscale CLI' 'FAIL' "status --json failed or timed out: $($statusResult.StdErr)"
        }
    }
    catch {
        Add-Check 'Tailscale CLI' 'FAIL' "Unable to query Tailscale: $($_.Exception.Message)"
    }
}
else {
    Add-Check 'Tailscale CLI' 'FAIL' 'tailscale.exe was not found.'
}

try {
    $firewallRules = @(Get-NetFirewallRule -Direction Inbound -Enabled True -ErrorAction Stop |
        Where-Object { $_.DisplayName -match 'Sunshine|Moonlight|Tailscale' })
    if ($firewallRules.Count -gt 0) {
        $ruleSummary = $firewallRules | ForEach-Object {
            "{0}[{1}/{2}]" -f $_.DisplayName, $_.Action, $_.Profile
        }
        Add-Check 'Existing firewall rules' 'INFO' (($ruleSummary | Select-Object -First 8) -join '; ')
    }
    else {
        Add-Check 'Existing firewall rules' 'WARN' 'No enabled inbound rule names mention Sunshine, Moonlight or Tailscale. This is informational; no rule was changed.'
    }
}
catch {
    Add-Check 'Existing firewall rules' 'WARN' "Firewall rules could not be enumerated: $($_.Exception.Message)"
}

Add-Check 'Internet exposure' 'INFO' 'No port forwarding or firewall changes were performed. Use Tailscale addresses, not public Moonlight/Sunshine port mappings.'
Add-Check 'Next device check' 'INFO' 'The handheld still needs its own Moonlight and Tailscale/TUN compatibility probe before cross-network support can be confirmed.'

$failureCount = @($script:Checks | Where-Object { $_.Status -eq 'FAIL' }).Count
$warningCount = @($script:Checks | Where-Object { $_.Status -eq 'WARN' }).Count
$report = [pscustomobject]@{
    Schema = 1
    Ready = ($failureCount -eq 0)
    FailureCount = $failureCount
    WarningCount = $warningCount
    Checks = $script:Checks
}

if ($AsJson) {
    $report | ConvertTo-Json -Depth 5
}
else {
    foreach ($check in $script:Checks) {
        Write-Output ("[{0,-4}] {1}: {2}" -f $check.Status, $check.Name, $check.Details)
    }
    Write-Output ("RESULT: {0}; failures={1}; warnings={2}" -f $(if ($report.Ready) { 'READY' } else { 'NOT READY' }), $failureCount, $warningCount)
}

# 0 表示本机基础条件齐全；1 表示存在必须处理的项目。诊断本身不修改系统。
exit $(if ($report.Ready) { 0 } else { 1 })
