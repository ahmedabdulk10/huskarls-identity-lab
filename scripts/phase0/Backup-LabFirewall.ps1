#Requires -Version 7.2
<#
.SYNOPSIS
    Downloads the running NH-FW01 configuration (config.xml) to C:\Lab\backups.
.DESCRIPTION
    config.xml holds password hashes and private keys, so it stays outside the repo
    in a locked folder. Keeps the newest backups and deletes older ones.
#>
[CmdletBinding()]
param(
    [string]$ConfigPath = (Join-Path $PSScriptRoot '..\..\config\lab.psd1'),
    [int]$Keep = 30
)

$ErrorActionPreference = 'Stop'
$cfg = Import-PowerShellDataFile -Path $ConfigPath
$fw  = $cfg.Firewall
function Write-Step([string]$Message) { Write-Host "==> $Message" -ForegroundColor Cyan }

$kv   = Get-Content -Path $fw.ApiKeyFile | ConvertFrom-StringData
$cred = [pscredential]::new($kv.key, (ConvertTo-SecureString $kv.secret -AsPlainText -Force))

$dir  = $cfg.Paths.Backups
New-Item -ItemType Directory -Force -Path $dir | Out-Null
$file = Join-Path $dir ('{0}-{1:yyyyMMdd-HHmmss}.xml' -f $fw.Hostname, (Get-Date))

Invoke-WebRequest -Uri "$($fw.Url)/api/core/backup/download/this" -Credential $cred -Authentication Basic -SkipCertificateCheck -OutFile $file

# A real backup is XML with an <opnsense> root. An error comes back as JSON instead.
try   { [xml]$xml = Get-Content -Path $file -Raw } catch { $xml = $null }
if (-not $xml -or -not $xml.opnsense) {
    Remove-Item -Path $file -Force
    throw 'Download was not an OPNsense config. Check the API key and its privileges.'
}

$nhRules = $xml.SelectNodes("//rule[starts-with(description, 'NH ')]").Count
$sizeKB  = [math]::Round((Get-Item $file).Length / 1KB)
Write-Step "Saved $file ($sizeKB KB)"
Write-Host "   firewall: $($xml.opnsense.system.hostname).$($xml.opnsense.system.domain)"
Write-Host "   NH rules in backup: $nhRules"

# Retention: keep the newest $Keep files
Get-ChildItem -Path $dir -Filter "$($fw.Hostname)-*.xml" |
    Sort-Object LastWriteTime -Descending |
    Select-Object -Skip $Keep |
    Remove-Item -Force