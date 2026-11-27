#Requires -Version 7.2
#Requires -RunAsAdministrator
#Requires -Modules Hyper-V
<#
.SYNOPSIS
    Builds the lab network: one internal NAT switch (WAN) and three private switches (T0, SRV, CLI).
.DESCRIPTION
    Idempotent: safe to run again. Anything that already exists and matches the config is left alone.
#>
[CmdletBinding()]
param(
    [string]$ConfigPath = (Join-Path $PSScriptRoot '..\..\config\lab.psd1')
)

$ErrorActionPreference = 'Stop'
$cfg = Import-PowerShellDataFile -Path $ConfigPath
$net = $cfg.Network
function Write-Step([string]$Message) { Write-Host "==> $Message" -ForegroundColor Cyan }

# 1. Switches
foreach ($seg in $net.Segments) {
    $existing = Get-VMSwitch -Name $seg.Switch -ErrorAction SilentlyContinue
    if ($existing) {
        if ($existing.SwitchType -ne $seg.Type) {
            throw "Switch $($seg.Switch) exists as $($existing.SwitchType), but the config says $($seg.Type). Fix it by hand, then rerun."
        }
        Write-Step "$($seg.Switch) already exists ($($seg.Type))"
    }
    else {
        New-VMSwitch -Name $seg.Switch -SwitchType $seg.Type | Out-Null
        Write-Step "Created $($seg.Switch) ($($seg.Type))"
    }
}

# 2. Host IP on the WAN switch (the internal switch gives the host its own adapter)
$wan   = $net.Segments | Where-Object Name -eq 'WAN'
$alias = "vEthernet ($($wan.Switch))"
$deadline = (Get-Date).AddSeconds(30)
while (-not (Get-NetAdapter -Name $alias -ErrorAction SilentlyContinue)) {
    if ((Get-Date) -gt $deadline) { throw "Host adapter '$alias' never appeared." }
    Start-Sleep -Seconds 2
}

$conflict = Get-NetIPAddress -IPAddress $wan.HostIP -ErrorAction SilentlyContinue | Where-Object InterfaceAlias -ne $alias
if ($conflict) { throw "$($wan.HostIP) is already used by $($conflict.InterfaceAlias)." }

if (Get-NetIPAddress -InterfaceAlias $alias -IPAddress $wan.HostIP -ErrorAction SilentlyContinue) {
    Write-Step "$alias already has $($wan.HostIP)"
}
else {
    New-NetIPAddress -InterfaceAlias $alias -IPAddress $wan.HostIP -PrefixLength $wan.Prefix | Out-Null
    Write-Step "Assigned $($wan.HostIP)/$($wan.Prefix) to $alias"
}

# 3. NAT so the lab reaches the internet through the host, without touching the home network
$nat = Get-NetNat -Name $net.NatName -ErrorAction SilentlyContinue
if ($nat) {
    if ($nat.InternalIPInterfaceAddressPrefix -ne $wan.Subnet) {
        throw "NAT $($net.NatName) exists with prefix $($nat.InternalIPInterfaceAddressPrefix), expected $($wan.Subnet)."
    }
    Write-Step "$($net.NatName) already exists ($($wan.Subnet))"
}
else {
    $others = Get-NetNat -ErrorAction SilentlyContinue
    if ($others) { Write-Warning "Other NAT networks exist: $($others.Name -join ', '). Overlapping prefixes will fail." }
    New-NetNat -Name $net.NatName -InternalIPInterfaceAddressPrefix $wan.Subnet | Out-Null
    Write-Step "Created NAT $($net.NatName) for $($wan.Subnet)"
}

# 4. Summary
Write-Host ''
Get-VMSwitch | Where-Object Name -like "$($cfg.Lab.Prefix)-*" | Format-Table Name, SwitchType -AutoSize
Get-NetIPAddress -InterfaceAlias $alias -AddressFamily IPv4 | Format-Table InterfaceAlias, IPAddress, PrefixLength -AutoSize
Get-NetNat -Name $net.NatName | Format-Table Name, InternalIPInterfaceAddressPrefix -AutoSize
