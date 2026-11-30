#Requires -Version 7.2
<#
.SYNOPSIS
    Applies config\firewall-policy.psd1 to NH-FW01 through the OPNsense API.
.DESCRIPTION
    Idempotent: safe to run again.
    1. Creates or updates every alias in the policy, then reloads aliases.
    2. Creates or updates every rule whose description starts with 'NH '.
       Managed rules no longer in the policy are deleted. Other rules are never touched.
    3. Applies the rules, then checks the API still answers.
    Safety: the script refuses to manage WAN rules. Management access to the firewall
    lives on WAN (the manual BOOTSTRAP rule), so this script can never cut it off.
.NOTES
    OPNsense 26.7:
    - Filter endpoints answer only to snake_case names (search_rule, add_rule).
    - search_rule needs show_all=1, or rules created through the API can be missed.
    - The savepoint and rollback API was removed. Every saved change is still kept
      in System, Configuration, History on the firewall.
.EXAMPLE
    .\scripts\phase0\Set-LabFirewallPolicy.ps1 -WhatIf    # preview, changes nothing
    .\scripts\phase0\Set-LabFirewallPolicy.ps1            # apply
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$ConfigPath = (Join-Path $PSScriptRoot '..\..\config\lab.psd1'),
    [string]$PolicyPath = (Join-Path $PSScriptRoot '..\..\config\firewall-policy.psd1')
)

$ErrorActionPreference = 'Stop'
$cfg    = Import-PowerShellDataFile -Path $ConfigPath
$policy = Import-PowerShellDataFile -Path $PolicyPath
$fw     = $cfg.Firewall
$prefix = 'NH '
$ifaces = $fw.Nics.OpnIf -join ','

function Write-Step([string]$Message) { Write-Host "==> $Message" -ForegroundColor Cyan }

# API credential from the locked secrets folder (never printed)
if (-not (Test-Path $fw.ApiKeyFile)) { throw "API key file not found: $($fw.ApiKeyFile)" }
$kv   = Get-Content -Path $fw.ApiKeyFile | ConvertFrom-StringData
$cred = [pscredential]::new($kv.key, (ConvertTo-SecureString $kv.secret -AsPlainText -Force))

function Invoke-Opn {
    param(
        [Parameter(Mandatory)][string]$Path,
        [ValidateSet('GET', 'POST')][string]$Method = 'GET',
        $Body,
        [int]$TimeoutSec = 30
    )
    $params = @{
        Uri                  = "$($fw.Url)/api/$Path"
        Method               = $Method
        Credential           = $cred
        Authentication       = 'Basic'
        SkipCertificateCheck = $true
        TimeoutSec           = $TimeoutSec
    }
    if ($Method -eq 'POST') {
        $params.ContentType = 'application/json'
        $params.Body        = if ($null -ne $Body) { $Body | ConvertTo-Json -Depth 5 } else { '{}' }
    }
    Invoke-RestMethod @params
}

function Assert-Saved($Response, [string]$What) {
    if ($Response.result -ne 'saved') {
        $detail = if ($Response.validations) { $Response.validations | ConvertTo-Json -Compress } else { $Response | ConvertTo-Json -Compress }
        throw "$What was rejected: $detail"
    }
}

function Get-ManagedRule {
    # show_all includes rules created through the API; interface covers every firewall interface
    $rows = (Invoke-Opn "firewall/filter/search_rule?show_all=1&current=1&rowCount=-1&interface=$ifaces").rows
    foreach ($row in ($rows | Where-Object { $_.description -like "$prefix*" })) {
        [pscustomobject]@{
            uuid             = if ($row.uuid) { $row.uuid } else { $row.'@attributes'.uuid }
            sequence         = [int]$row.sequence
            interface        = $row.interface
            action           = $row.action
            protocol         = $row.protocol
            source_net       = $row.source_net
            destination_net  = $row.destination_net
            destination_port = $row.destination_port
            description      = $row.description
        }
    }
}

# Segment names (SRV, CLI) map to OPNsense interface keys (opt1, opt2) from lab.psd1
$ifMap = @{}
foreach ($nic in $fw.Nics) { $ifMap[$nic.Name] = $nic.OpnIf }

# Check the policy before touching the firewall
foreach ($r in $policy.Rules) {
    if (-not $r.Description.StartsWith($prefix)) { throw "Rule '$($r.Description)' must start with '$prefix'." }
    if (-not $ifMap.ContainsKey($r.Segment))   { throw "Rule '$($r.Description)' uses unknown segment '$($r.Segment)'." }
    if ($r.Segment -eq 'WAN')                   { throw "Rule '$($r.Description)' targets WAN. WAN holds the management path and is managed by hand." }
}
$dupes = $policy.Rules.Description | Group-Object | Where-Object Count -gt 1
if ($dupes) { throw "Duplicate rule descriptions: $($dupes.Name -join ', ')" }

Write-Step "Connecting to $($fw.Url)"
$null = Invoke-Opn 'firewall/filter/search_rule?current=1&rowCount=1'

# 1. Aliases
Write-Step 'Aliases'
foreach ($a in $policy.Aliases) {
    $body = @{ alias = @{
        enabled     = '1'
        name        = $a.Name
        type        = $a.Type
        content     = ($a.Content -join "`n")
        description = $a.Description
    } }
    $uuid = (Invoke-Opn "firewall/alias/getAliasUUID/$($a.Name)").uuid
    if ($uuid) {
        if ($PSCmdlet.ShouldProcess($a.Name, 'Update alias')) {
            Assert-Saved (Invoke-Opn "firewall/alias/setItem/$uuid" POST $body) "Alias $($a.Name)"
            Write-Host "   updated $($a.Name)"
        }
    }
    elseif ($PSCmdlet.ShouldProcess($a.Name, 'Create alias')) {
        Assert-Saved (Invoke-Opn 'firewall/alias/addItem' POST $body) "Alias $($a.Name)"
        Write-Host "   created $($a.Name)"
    }
}
if ($PSCmdlet.ShouldProcess('all aliases', 'Reload')) {
    $null = Invoke-Opn 'firewall/alias/reconfigure' POST
}

# 2. Rules
Write-Step 'Rules'
$managed = @(Get-ManagedRule)
$changed = $false

foreach ($r in ($policy.Rules | Sort-Object { $_.Seq })) {
    $body = @{ rule = @{
        enabled          = '1'
        sequence         = "$($r.Seq)"
        action           = $r.Action
        quick            = '1'
        interface        = $ifMap[$r.Segment]
        direction        = 'in'
        ipprotocol       = 'inet'
        protocol         = $r.Protocol
        source_net       = $r.Source
        destination_net  = $r.Destination
        destination_port = if ($r.Port) { $r.Port } else { '' }
        log              = if ($r.Log) { '1' } else { '0' }
        description      = $r.Description
    } }
    $match = $managed | Where-Object { $_.description -eq $r.Description } | Select-Object -First 1
    if ($match) {
        if ($PSCmdlet.ShouldProcess($r.Description, 'Update rule')) {
            Assert-Saved (Invoke-Opn "firewall/filter/set_rule/$($match.uuid)" POST $body) $r.Description
            Write-Host "   updated $($r.Description)"
            $changed = $true
        }
    }
    elseif ($PSCmdlet.ShouldProcess($r.Description, 'Create rule')) {
        Assert-Saved (Invoke-Opn 'firewall/filter/add_rule' POST $body) $r.Description
        Write-Host "   created $($r.Description)"
        $changed = $true
    }
}

# Managed rules that are no longer in the policy get removed
foreach ($old in ($managed | Where-Object { $_.description -notin $policy.Rules.Description })) {
    if ($PSCmdlet.ShouldProcess($old.description, 'Delete rule')) {
        $res = Invoke-Opn "firewall/filter/del_rule/$($old.uuid)" POST
        if ($res.result -ne 'deleted') { throw "Delete failed for $($old.description)" }
        Write-Host "   deleted $($old.description)"
        $changed = $true
    }
}

# 3. Apply, then confirm the firewall still answers
if ($changed) {
    Write-Step 'Applying rules'
    $null = Invoke-Opn 'firewall/filter/apply' POST
    Start-Sleep -Seconds 3
    try   { $null = Invoke-Opn 'firewall/filter/search_rule?current=1&rowCount=1' -TimeoutSec 10 }
    catch { throw "Lost contact after apply. At the NH-FW01 console run 'pfctl -d', fix the policy, then rerun. Older versions are in System, Configuration, History." }
    Write-Step 'Applied. Firewall still reachable.'
}

# Summary
Write-Host ''
Get-ManagedRule | Sort-Object sequence |
    Format-Table sequence, interface, action, protocol, source_net, destination_net, destination_port, description -AutoSize