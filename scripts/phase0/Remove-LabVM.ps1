#Requires -Version 7.2
#Requires -RunAsAdministrator
#Requires -Modules Hyper-V
<#
.SYNOPSIS
    Removes lab VMs and their files. Refuses to remove the firewall or anything outside the lab prefix.
.DESCRIPTION
    Turns the VM off, removes it from Hyper-V, then deletes its folder (including its differencing disk).
    Base images are never touched. Asks for confirmation unless -Confirm:$false is given.
.EXAMPLE
    .\scripts\phase0\Remove-LabVM.ps1 -Name NH-TST-T0, NH-TST-SRV, NH-TST-CLI
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory)][string[]]$Name,
    [string]$ConfigPath = (Join-Path $PSScriptRoot '..\..\config\lab.psd1')
)

$ErrorActionPreference = 'Stop'
$cfg = Import-PowerShellDataFile -Path $ConfigPath
function Write-Step([string]$Message) { Write-Host "==> $Message" -ForegroundColor Cyan }

foreach ($n in $Name) {
    if ($n -eq $cfg.Firewall.VMName) { throw "$n is the firewall. Remove it by hand if you really mean it." }
    if (-not $n.StartsWith("$($cfg.Lab.Prefix)-")) { throw "$n is not a lab VM (no $($cfg.Lab.Prefix)- prefix)." }

    $vm  = Get-VM -Name $n -ErrorAction SilentlyContinue
    $dir = Join-Path $cfg.Paths.VMs $n
    if (-not $vm -and -not (Test-Path $dir)) { Write-Step "$n not found. Nothing to do."; continue }

    if ($PSCmdlet.ShouldProcess($n, 'Remove VM and delete its files')) {
        if ($vm) {
            if ($vm.State -ne 'Off') { Stop-VM -Name $n -TurnOff -Force }
            Remove-VM -Name $n -Force
        }
        if (Test-Path $dir) { Remove-Item -Path $dir -Recurse -Force }
        Write-Step "Removed $n"
    }
}