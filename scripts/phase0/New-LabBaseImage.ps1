#Requires -Version 7.2
#Requires -RunAsAdministrator
#Requires -Modules Hyper-V, Storage, Dism
<#
.SYNOPSIS
    Builds the golden base disks (VHDX) from the ISOs, one per entry in BaseImages.
.DESCRIPTION
    For each image: create a dynamic GPT VHDX, partition it for UEFI (EFI, MSR, Windows),
    apply the Windows edition with DISM, make it bootable with bcdboot, then mark the file read only.
    The disk is never booted. VMs use it as the parent of a differencing disk, so each VM
    runs setup fresh and gets its own identity.
    Idempotent: an image that already exists is skipped. A failed build never leaves a usable
    looking file behind, because it builds under a .partial name and renames only at the end.
.EXAMPLE
    .\scripts\phase0\New-LabBaseImage.ps1                      # build all
    .\scripts\phase0\New-LabBaseImage.ps1 -Name WS2025-Core    # build one
#>
[CmdletBinding()]
param(
    [string]$ConfigPath = (Join-Path $PSScriptRoot '..\..\config\lab.psd1'),
    [string[]]$Name
)

$ErrorActionPreference = 'Stop'
$cfg = Import-PowerShellDataFile -Path $ConfigPath
function Write-Step([string]$Message) { Write-Host "==> $Message" -ForegroundColor Cyan }

New-Item -ItemType Directory -Force -Path $cfg.Paths.Base | Out-Null
$images = $cfg.BaseImages
if ($Name) { $images = $images | Where-Object { $_.Name -in $Name } }

foreach ($img in $images) {
    $vhd     = Join-Path $cfg.Paths.Base "$($img.Name).vhdx"
    $partial = Join-Path $cfg.Paths.Base "$($img.Name).partial.vhdx"
    if (Test-Path $vhd) { Write-Step "$($img.Name) already exists. Skipping."; continue }

    $iso = Join-Path $cfg.Paths.Iso $cfg.Iso[$img.Iso]
    if (-not (Test-Path $iso)) { throw "ISO not found: $iso" }

    # Clean up anything a failed earlier run left behind
    if (Test-Path $partial) {
        Dismount-VHD -Path $partial -ErrorAction SilentlyContinue
        Remove-Item -Path $partial -Force
    }
    Dismount-DiskImage -ImagePath $iso -ErrorAction SilentlyContinue | Out-Null

    $start = Get-Date
    Write-Step "$($img.Name): building from $($cfg.Iso[$img.Iso]), index $($img.Index)"
    $isoMounted = $false
    $vhdMounted = $false
    try {
        # Find the install image inside the ISO and confirm the edition
        $isoDrive   = (Mount-DiskImage -ImagePath $iso -PassThru | Get-Volume).DriveLetter
        $isoMounted = $true
        $wim        = Get-ChildItem "${isoDrive}:\sources\install.*" | Select-Object -First 1
        $edition    = (Get-WindowsImage -ImagePath $wim.FullName -Index $img.Index).ImageName
        Write-Host "   edition: $edition"

        # Blank disk, GPT, no leftover partitions
        New-VHD -Path $partial -SizeBytes ([int64]$img.SizeGB * 1GB) -Dynamic | Out-Null
        $disk       = Mount-VHD -Path $partial -Passthru | Get-Disk
        $vhdMounted = $true
        Initialize-Disk -Number $disk.Number -PartitionStyle GPT
        Get-Partition -DiskNumber $disk.Number -ErrorAction SilentlyContinue | Remove-Partition -Confirm:$false

        # UEFI layout. The EFI partition is created as basic data so it can be formatted,
        # then switched to the EFI type and given a temporary drive letter.
        $efi = New-Partition -DiskNumber $disk.Number -Size 260MB -GptType '{ebd0a0a2-b9e5-4433-87c0-68b6b72699c7}'
        Format-Volume -Partition $efi -FileSystem FAT32 -NewFileSystemLabel 'System' -Force -Confirm:$false | Out-Null
        $efi | Set-Partition -GptType '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}'
        $efi | Add-PartitionAccessPath -AssignDriveLetter
        $efiLetter = (Get-Partition -DiskNumber $disk.Number -PartitionNumber $efi.PartitionNumber).DriveLetter

        New-Partition -DiskNumber $disk.Number -Size 16MB -GptType '{e3c9e316-0b5c-4db8-817d-f92df00215ae}' | Out-Null

        $win = New-Partition -DiskNumber $disk.Number -UseMaximumSize -GptType '{ebd0a0a2-b9e5-4433-87c0-68b6b72699c7}' -AssignDriveLetter
        Format-Volume -Partition $win -FileSystem NTFS -NewFileSystemLabel 'Windows' -Force -Confirm:$false | Out-Null
        $winLetter = (Get-Partition -DiskNumber $disk.Number -PartitionNumber $win.PartitionNumber).DriveLetter

        # Lay Windows onto the disk (the slow part, a few minutes)
        Write-Host "   applying image to ${winLetter}: (a few minutes)"
        Expand-WindowsImage -ImagePath $wim.FullName -Index $img.Index -ApplyPath "${winLetter}:\" | Out-Null

        # Make it bootable on UEFI
        & bcdboot "${winLetter}:\Windows" /s "${efiLetter}:" /f UEFI | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "bcdboot failed with exit code $LASTEXITCODE" }
    }
    finally {
        if ($vhdMounted) { Dismount-VHD -Path $partial -ErrorAction SilentlyContinue }
        if ($isoMounted) { Dismount-DiskImage -ImagePath $iso -ErrorAction SilentlyContinue | Out-Null }
    }

    # Only a complete build gets the real name, then it is locked
    Rename-Item -Path $partial -NewName "$($img.Name).vhdx"
    Set-ItemProperty -Path $vhd -Name IsReadOnly -Value $true
    $mins = [math]::Round(((Get-Date) - $start).TotalMinutes, 1)
    Write-Step "$($img.Name) ready: $([math]::Round((Get-Item $vhd).Length / 1GB, 1)) GB in $mins min"
}