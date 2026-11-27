#Requires -Version 7.2
#Requires -RunAsAdministrator
#Requires -Modules Hyper-V
<#
.SYNOPSIS
    Creates the OPNsense firewall VM with one NIC per segment and boots it from the OPNsense ISO.
.DESCRIPTION
    Gen 2 VM, Secure Boot off, static memory, static MACs. Starts with 1 vCPU because of a
    Hyper-V boot bug in the OPNsense 26.7 ISO. Raised to 2 after the firewall is updated.
#>
[CmdletBinding()]
param(
    [string]$ConfigPath = (Join-Path $PSScriptRoot '..\..\config\lab.psd1')
)

$ErrorActionPreference = 'Stop'
$cfg = Import-PowerShellDataFile -Path $ConfigPath
$fw  = $cfg.Firewall
function Write-Step([string]$Message) { Write-Host "==> $Message" -ForegroundColor Cyan }

if (Get-VM -Name $fw.VMName -ErrorAction SilentlyContinue) {
    Write-Step "$($fw.VMName) already exists. Nothing to do."
    return
}

$iso = Join-Path $cfg.Paths.Iso $cfg.Iso.OPNsense
if (-not (Test-Path $iso)) { throw "ISO not found: $iso" }
foreach ($nic in $fw.Nics) {
    if (-not (Get-VMSwitch -Name $nic.Switch -ErrorAction SilentlyContinue)) {
        throw "Switch $($nic.Switch) is missing. Run New-LabNetwork.ps1 first."
    }
}

# Disk and VM
$vmRoot = $cfg.Paths.VMs
$vhd    = Join-Path $vmRoot "$($fw.VMName)\$($fw.VMName)-OS.vhdx"
New-Item -ItemType Directory -Force -Path (Split-Path $vhd) | Out-Null
New-VHD -Path $vhd -SizeBytes ([int64]$fw.DiskGB * 1GB) -Dynamic | Out-Null
Write-Step "Created $($fw.DiskGB)GB dynamic disk"

New-VM -Name $fw.VMName -Generation 2 -MemoryStartupBytes ([int64]$fw.MemoryMB * 1MB) -VHDPath $vhd -Path $vmRoot | Out-Null
Set-VMMemory    -VMName $fw.VMName -DynamicMemoryEnabled $false
Set-VMProcessor -VMName $fw.VMName -Count $fw.CpuInstall
Set-VM -Name $fw.VMName -AutomaticCheckpointsEnabled $false -AutomaticStartAction Start -AutomaticStopAction ShutDown
Write-Step "VM created: Gen 2, $($fw.MemoryMB)MB static memory, $($fw.CpuInstall) vCPU for install"

# One NIC per segment, in order, with static MACs
Get-VMNetworkAdapter -VMName $fw.VMName | Remove-VMNetworkAdapter
foreach ($nic in $fw.Nics) {
    Add-VMNetworkAdapter -VMName $fw.VMName -Name $nic.Name -SwitchName $nic.Switch -StaticMacAddress $nic.Mac
    Write-Step "NIC $($nic.Name) on $($nic.Switch), MAC $($nic.Mac)"
}

# Boot from the ISO, Secure Boot off for FreeBSD
Add-VMDvdDrive -VMName $fw.VMName -Path $iso
Set-VMFirmware -VMName $fw.VMName -EnableSecureBoot Off -FirstBootDevice (Get-VMDvdDrive -VMName $fw.VMName)
Write-Step "Secure Boot off, booting from $($cfg.Iso.OPNsense)"

Start-VM -Name $fw.VMName
Write-Step "Started $($fw.VMName). Opening the console."
vmconnect.exe localhost $fw.VMName