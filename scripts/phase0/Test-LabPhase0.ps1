#Requires -Version 7.2
#Requires -RunAsAdministrator
#Requires -Modules Hyper-V
<#
.SYNOPSIS
    Proves the Phase 0 segmentation with real traffic between the test VMs.
.DESCRIPTION
    Reads config\segmentation-tests.psd1, then:
    1. Prepares each test VM over PowerShell Direct: turns off its own Windows Firewall (test VMs only,
       so results reflect the network firewall alone), adds stand in IPs, and starts TCP listeners.
    2. Runs every test from inside its source VM. TCP results: Open (connected), Timeout (silently
       dropped, which is how a firewall block looks), Rejected (something answered with a refusal).
    3. Prints PASS or FAIL per test and writes the evidence to docs\evidence\phase0-segmentation.md.
    Every Block test has an Allow control proving the target listens, so a Timeout can only come from
    the network firewall. Exit code 1 if any test fails.
#>
[CmdletBinding()]
param(
    [string]$ConfigPath = (Join-Path $PSScriptRoot '..\..\config\lab.psd1'),
    [string]$TestPath   = (Join-Path $PSScriptRoot '..\..\config\segmentation-tests.psd1'),
    [string]$ReportPath = (Join-Path $PSScriptRoot '..\..\docs\evidence\phase0-segmentation.md'),
    [int]$TimeoutMs = 2000
)

$ErrorActionPreference = 'Stop'
$cfg   = Import-PowerShellDataFile -Path $ConfigPath
$suite = Import-PowerShellDataFile -Path $TestPath
function Write-Step([string]$Message) { Write-Host "==> $Message" -ForegroundColor Cyan }

$pw = Get-Content -Path $cfg.LocalAdmin.PasswordFile -Raw
function Get-VmCredential($Vm) {
    $type = ($cfg.BaseImages | Where-Object { $_.Name -eq $Vm.Image }).Type
    $user = if ($type -eq 'Client') { $cfg.LocalAdmin.ClientUser } else { 'Administrator' }
    [pscredential]::new($user, (ConvertTo-SecureString $pw -AsPlainText -Force))
}

# 0. Test VMs must exist and be running
foreach ($vm in $suite.Vms) {
    $v = Get-VM -Name $vm.Name -ErrorAction SilentlyContinue
    if (-not $v) { throw "$($vm.Name) is missing. Build it with New-LabVM.ps1 first." }
    if ($v.State -ne 'Running') { throw "$($vm.Name) is $($v.State). Start it, wait a minute, then rerun." }
}

$extIp = (Resolve-DnsName -Name $suite.ExternalHost -Type A -DnsOnly | Where-Object Type -eq 'A' | Select-Object -First 1).IPAddress
if (-not $extIp) { throw "Could not resolve $($suite.ExternalHost) on the host." }
Write-Step "External test host: $($suite.ExternalHost) ($extIp)"

# 1. Prepare: host firewall off (test VMs only), stand in IPs, listeners as a SYSTEM scheduled task
$listener = @'
$listeners = foreach ($p in @(__PORTS__)) {
    try { $l = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Any, $p); $l.Start(); $l } catch { }
}
while ($true) {
    foreach ($l in $listeners) { while ($l.Pending()) { $l.AcceptTcpClient().Close() } }
    Start-Sleep -Milliseconds 200
}
'@
$listener = $listener.Replace('__PORTS__', ($suite.ListenPorts -join ', '))
$encoded  = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($listener))

Write-Step 'Preparing test VMs'
foreach ($vm in $suite.Vms) {
    $extra = @($vm.ExtraIPs | Where-Object { $_ })
    $listening = Invoke-Command -VMName $vm.Name -Credential (Get-VmCredential $vm) -ArgumentList $encoded, $extra, $suite.ListenPorts -ScriptBlock {
        param($enc, $extraIPs, $ports)
        Set-NetFirewallProfile -Profile Domain, Private, Public -Enabled False
        $nic = Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1
        foreach ($ip in $extraIPs) {
            if (-not (Get-NetIPAddress -IPAddress $ip -ErrorAction SilentlyContinue)) {
                New-NetIPAddress -InterfaceIndex $nic.ifIndex -IPAddress $ip -PrefixLength 24 -SkipAsSource $true | Out-Null
            }
        }
        $action    = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -NonInteractive -WindowStyle Hidden -EncodedCommand $enc"
        $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
        $settings  = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
        Register-ScheduledTask -TaskName 'NH-TestListener' -Action $action -Principal $principal -Settings $settings -Force | Out-Null
        Start-ScheduledTask -TaskName 'NH-TestListener'
        Start-Sleep -Seconds 3
        $up = Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue |
            Where-Object { $_.LocalPort -in $ports } | Select-Object -ExpandProperty LocalPort -Unique | Sort-Object
        $up -join ', '
    }
    Write-Host "   $($vm.Name) [$((@($vm.IP) + $extra) -join ', ')]: listening on $listening"
}

# 2. Probe from inside each source VM
$probe = {
    param($tests, $timeoutMs)
    foreach ($t in $tests) {
        $got = if ($t.Type -eq 'Dns') {
            try { $null = Resolve-DnsName -Name $t.Query -Server $t.To -DnsOnly -QuickTimeout -ErrorAction Stop; 'Resolved' }
            catch { 'Failed' }
        }
        else {
            $client = if ($t.Source) {
                [System.Net.Sockets.TcpClient]::new([System.Net.IPEndPoint]::new([System.Net.IPAddress]::Parse($t.Source), 0))
            } else { [System.Net.Sockets.TcpClient]::new() }
            try   { if ($client.ConnectAsync($t.To, [int]$t.Port).Wait($timeoutMs)) { 'Open' } else { 'Timeout' } }
            catch { 'Rejected' }
            finally { $client.Dispose() }
        }
        [pscustomobject]@{ Id = $t.Id; Got = $got }
    }
}

Write-Step "Running $($suite.Tests.Count) tests"
$results = @{}
foreach ($vm in $suite.Vms) {
    $batch = foreach ($t in ($suite.Tests | Where-Object { $_.From -eq $vm.Name })) {
        $c = $t.Clone()
        if ($c.To -eq 'EXTERNAL') { $c.To = $extIp }
        if ($c.Type -eq 'Dns')    { $c.Query = $suite.ExternalHost }
        $c
    }
    if (-not $batch) { continue }
    $out = Invoke-Command -VMName $vm.Name -Credential (Get-VmCredential $vm) -ScriptBlock $probe -ArgumentList @($batch), $TimeoutMs
    foreach ($o in $out) { $results[$o.Id] = $o.Got }
}

# 3. Score and report
$report = foreach ($t in $suite.Tests) {
    $want = if ($t.Type -eq 'Dns') { if ($t.Expect -eq 'Allow') { 'Resolved' } else { 'Failed' } }
            else                   { if ($t.Expect -eq 'Allow') { 'Open' } else { 'Timeout' } }
    $to = if ($t.Type -eq 'Dns')       { "$($t.To) (DNS $($suite.ExternalHost))" }
          elseif ($t.To -eq 'EXTERNAL') { "$($suite.ExternalHost):$($t.Port)" }
          else                          { "$($t.To):$($t.Port)" }
    $got = $results[$t.Id]
    [pscustomobject]@{
        Id     = $t.Id
        From   = if ($t.Source) { "$($t.From) as $($t.Source)" } else { $t.From }
        To     = $to
        Expect = $t.Expect
        Got    = $got
        Result = if ($got -eq $want) { 'PASS' } else { 'FAIL' }
        Why    = $t.Why
    }
}

$report | Format-Table Id, From, To, Expect, Got, Result, Why -AutoSize | Out-String -Width 220 | Write-Host
$failed = @($report | Where-Object Result -eq 'FAIL')
$passed = $report.Count - $failed.Count

New-Item -ItemType Directory -Force -Path (Split-Path $ReportPath) | Out-Null
$lines = @(
    '# Phase 0 segmentation test'
    ''
    "Run $(Get-Date -Format 'yyyy-MM-dd HH:mm') from inside the test VMs over PowerShell Direct. $passed of $($report.Count) passed."
    ''
    'Allow means a TCP connection opened (or DNS resolved). Block means the connection timed out, which is how a firewall drop looks.'
    'Each Block test has an Allow control from T0 proving the target was listening, so the block came from the network firewall.'
    ''
    '| Id | From | To | Expect | Got | Result | Why |'
    '|---|---|---|---|---|---|---|'
)
$lines += foreach ($r in $report) { "| $($r.Id) | $($r.From) | $($r.To) | $($r.Expect) | $($r.Got) | $($r.Result) | $($r.Why) |" }
Set-Content -Path $ReportPath -Value $lines -Encoding utf8
Write-Step "Evidence written to $ReportPath"

if ($failed) {
    Write-Host "$($failed.Count) FAILED: $($failed.Id -join ', ')" -ForegroundColor Red
    exit 1
}
Write-Host "All $passed tests passed." -ForegroundColor Green