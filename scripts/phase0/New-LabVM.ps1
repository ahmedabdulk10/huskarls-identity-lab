#Requires -Version 7.2
#Requires -RunAsAdministrator
#Requires -Modules Hyper-V
<#
.SYNOPSIS
    Creates a lab VM from a base image: differencing disk, answer file, network, static IP.
.DESCRIPTION
    1. Creates a differencing disk on top of the read only base image.
    2. Writes a filled in answer file into the new disk (name, time zone, local admin password).
    3. Creates a Gen 2 VM with Secure Boot on the segment's switch, plus a virtual TPM for clients.
    4. Boots it, waits for PowerShell Direct, sets the static IP, then deletes the answer file copy.
    The local admin password is generated once into the secrets folder and reused by every VM.
    Idempotent: if the VM already exists, nothing happens.
.EXAMPLE
    .\scripts\phase0\New-LabVM.ps1 -Name NH-TST-SRV -Image WS2025-Core -Segment SRV -IPAddress 10.10.20.250
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateLength(1, 15)][string]$Name,
    [Parameter(Mandatory)][string]$Image,
    [Parameter(Mandatory)][ValidateSet('T0', 'SRV', 'CLI')][string]$Segment,
    [string]$IPAddress,
    [int]$MemoryMB = 2048,
    [int]$Cpu = 2,
    [string]$ConfigPath = (Join-Path $PSScriptRoot '..\..\config\lab.psd1')
)

$ErrorActionPreference = 'Stop'
$cfg = Import-PowerShellDataFile -Path $ConfigPath
function Write-Step([string]$Message) { Write-Host "==> $Message" -ForegroundColor Cyan }

function ConvertTo-UnattendPassword([string]$Plain, [string]$Suffix) {
    # Unattend "PlainText false" format: base64 of UTF-16LE (password + field name). Encoding, not encryption.
    [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($Plain + $Suffix))
}

if (Get-VM -Name $Name -ErrorAction SilentlyContinue) { Write-Step "$Name already exists. Nothing to do."; return }

# Check inputs before creating anything
$img = $cfg.BaseImages | Where-Object { $_.Name -eq $Image }
if (-not $img) { throw "Unknown image '$Image'. Choose from: $($cfg.BaseImages.Name -join ', ')" }
$base = Join-Path $cfg.Paths.Base "$Image.vhdx"
if (-not (Test-Path $base)) { throw "Base image missing: $base. Run New-LabBaseImage.ps1 first." }

$seg = $cfg.Network.Segments | Where-Object { $_.Name -eq $Segment }
if ($IPAddress -and -not $IPAddress.StartsWith(($seg.Gateway -replace '\.\d+$', '.'))) {
    throw "$IPAddress is not in segment $Segment ($($seg.Subnet))."
}

# Local admin password: generated once into the locked secrets folder, never printed
$pwFile = $cfg.LocalAdmin.PasswordFile
if (-not (Test-Path $pwFile)) {
    $chars = [char[]]'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#%*+='
    do {
        $new = -join (1..24 | ForEach-Object { $chars[[Security.Cryptography.RandomNumberGenerator]::GetInt32($chars.Length)] })
    } until ($new -cmatch '[A-Z]' -and $new -cmatch '[a-z]' -and $new -match '\d' -and $new -match '[^A-Za-z0-9]')
    Set-Content -Path $pwFile -Value $new -NoNewline
    Write-Step "Generated the local admin password into $pwFile"
}
$pw = Get-Content -Path $pwFile -Raw

$isClient  = $img.Type -eq 'Client'
$adminUser = if ($isClient) { $cfg.LocalAdmin.ClientUser } else { 'Administrator' }
$cred      = [pscredential]::new($adminUser, (ConvertTo-SecureString $pw -AsPlainText -Force))

# 1. Differencing disk on top of the read only base
$vmDir = Join-Path $cfg.Paths.VMs $Name
$disk  = Join-Path $vmDir "$Name-OS.vhdx"
New-Item -ItemType Directory -Force -Path $vmDir | Out-Null
New-VHD -Path $disk -ParentPath $base -Differencing | Out-Null
Write-Step "Differencing disk on $Image"

# 2. Fill in the answer file and write it into the new disk
$template = if ($isClient) { 'unattend-client.xml' } else { 'unattend-server.xml' }
$xml = Get-Content -Path (Join-Path $PSScriptRoot "..\..\templates\$template") -Raw
$values = @{
    COMPUTERNAME  = $Name
    TIMEZONE      = $cfg.Lab.TimeZone
    LOCALE        = $cfg.Lab.Locale
    ADMINPASSWORD = ConvertTo-UnattendPassword $pw 'AdministratorPassword'
    LOCALADMIN    = $cfg.LocalAdmin.ClientUser
    LOCALPASSWORD = ConvertTo-UnattendPassword $pw 'Password'
}
foreach ($k in $values.Keys) { $xml = $xml.Replace("{{$k}}", $values[$k]) }
if ($xml -match '\{\{\w+\}\}') { throw "Unfilled placeholder in $($template): $($Matches[0])" }

$mounted = Mount-VHD -Path $disk -Passthru | Get-Disk
try {
    $winPart = Get-Partition -DiskNumber $mounted.Number | Where-Object Type -eq 'Basic' | Sort-Object Size -Descending | Select-Object -First 1
    if ($winPart.DriveLetter -notmatch '[A-Z]') {
        $winPart | Add-PartitionAccessPath -AssignDriveLetter
        $winPart = Get-Partition -DiskNumber $mounted.Number -PartitionNumber $winPart.PartitionNumber
    }
    $panther = "$($winPart.DriveLetter):\Windows\Panther"
    New-Item -ItemType Directory -Force -Path $panther | Out-Null
    Set-Content -Path (Join-Path $panther 'unattend.xml') -Value $xml -Encoding utf8
}
finally {
    Dismount-VHD -Path $disk
}
Write-Step "Answer file written ($template)"

# 3. Create the VM
New-VM -Name $Name -Generation 2 -MemoryStartupBytes ([int64]$MemoryMB * 1MB) -VHDPath $disk -Path $cfg.Paths.VMs -SwitchName $seg.Switch | Out-Null
Set-VMMemory    -VMName $Name -DynamicMemoryEnabled $false
Set-VMProcessor -VMName $Name -Count $Cpu
Set-VMFirmware  -VMName $Name -EnableSecureBoot On -SecureBootTemplate MicrosoftWindows
Set-VM -Name $Name -AutomaticCheckpointsEnabled $false -AutomaticStartAction Nothing -AutomaticStopAction ShutDown
Enable-VMIntegrationService -VMName $Name -Name 'Guest Service Interface'
if ($isClient) {
    Set-VMKeyProtector -VMName $Name -NewLocalKeyProtector
    Enable-VMTPM -VMName $Name
}
Write-Step "VM created: $($MemoryMB)MB, $Cpu vCPU, Secure Boot, switch $($seg.Switch)$(if ($isClient) { ', vTPM' })"

# 4. First boot, then configure over PowerShell Direct (works with no network)
Start-VM -Name $Name
Write-Step 'Waiting for setup to finish (a few minutes)'
$deadline = (Get-Date).AddMinutes(15)
while ($true) {
    try {
        $reply = Invoke-Command -VMName $Name -Credential $cred -ScriptBlock { $env:COMPUTERNAME } -ErrorAction Stop
        if ($reply -eq $Name) { break }
    }
    catch { }
    if ((Get-Date) -gt $deadline) { throw "$Name did not finish setup in 15 minutes. Open it with vmconnect to see where it stopped." }
    Start-Sleep -Seconds 15
}
Write-Step "$Name is up and answering over PowerShell Direct"

Invoke-Command -VMName $Name -Credential $cred -ArgumentList $IPAddress, $seg.Prefix, $seg.Gateway -ScriptBlock {
    param($ip, $prefix, $gateway)
    if ($ip) {
        $nic = Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1
        Get-NetIPAddress -InterfaceIndex $nic.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Remove-NetIPAddress -Confirm:$false
        Get-NetRoute -InterfaceIndex $nic.ifIndex -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Remove-NetRoute -Confirm:$false
        New-NetIPAddress -InterfaceIndex $nic.ifIndex -IPAddress $ip -PrefixLength $prefix -DefaultGateway $gateway | Out-Null
        Set-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -ServerAddresses $gateway
    }
    # The answer file held the admin password (only base64 encoded), so remove every copy
    Remove-Item -Path "$env:windir\Panther\unattend.xml", "$env:windir\Panther\unattend\unattend.xml" -Force -ErrorAction SilentlyContinue
}
if ($IPAddress) { Write-Step "Static IP $IPAddress/$($seg.Prefix), gateway and DNS $($seg.Gateway)" }

# Summary, read back from inside the VM
Invoke-Command -VMName $Name -Credential $cred -ScriptBlock {
    $ipcfg = Get-NetIPConfiguration | Where-Object IPv4Address | Select-Object -First 1
    [pscustomobject]@{
        Name            = $env:COMPUTERNAME
        OS              = (Get-CimInstance Win32_OperatingSystem).Caption
        IPv4            = $ipcfg.IPv4Address.IPAddress
        Gateway         = $ipcfg.IPv4DefaultGateway.NextHop
        AnswerFileGone  = -not (Test-Path "$env:windir\Panther\unattend.xml")
    }
} | Format-List Name, OS, IPv4, Gateway, AnswerFileGone