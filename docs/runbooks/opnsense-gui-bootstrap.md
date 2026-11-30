# NH-FW01 GUI bootstrap (Phase 0, step 6)

The only manual firewall steps. Everything after this is code:
`Set-LabFirewallPolicy.ps1` (aliases and rules) and `Backup-LabFirewall.ps1` (config backup).

## 1. First access
WAN denies all inbound and the host sits on WAN, so the GUI is unreachable at first.
1. Console, option 8: `pfctl -d` (filter off until the next Apply or reboot).
2. Browse to https://10.10.0.2. Match the certificate SHA-256 fingerprint to the one on the console menu.
3. Log in as root. Skip the setup wizard by clicking the logo.

## 2. Bootstrap rule (management path)
1. Interfaces, [WAN]: uncheck **Block private networks** (WAN is a private lab network). Keep **Block bogon networks**. Save.
2. Firewall, Rules, add:

| Field | Value |
|---|---|
| Interface | WAN |
| Direction | in |
| Version | IPv4 |
| Protocol | TCP |
| Source | 10.10.0.1/32 |
| Source port | any |
| Destination | This Firewall |
| Destination port | 443 |
| Log | on |
| Description | BOOTSTRAP host to firewall GUI and API |

3. Save, then Apply. Apply turns pf back on.
4. Verify: console `pfctl -s info | head -1` shows Enabled. Host `Test-NetConnection 10.10.0.2 -Port 443` is True, and ping to 10.10.0.2 fails.

## 3. Names
- System, Settings, General: hostname `nh-fw01`, domain `ad.huskarls.football`, time zone `America/Chicago`.
- Interface descriptions: LAN = T0, OPT1 = SRV, OPT2 = CLI. The API still uses lan, opt1, opt2.

## 4. Service account
System, Access, Users, add `svc.opnsense`: scrambled password, login shell none, no group.

| Privilege | Needed for |
|---|---|
| Firewall: Alias: Edit | alias create and update |
| Firewall: Aliases | alias lookups |
| Firewall: Rules [new] | rule search, create, update, delete, apply |
| Diagnostics: Configuration History | config backup download |

- API key description: `huskarls lab scripts`. Move the downloaded file to `C:\Lab\secrets\opnsense-apikey.txt`. Never commit or print it.
- Negative test: `/api/core/firmware/status` returns 403 Forbidden.
- Known gap: Configuration History also allows restoring old configs. OPNsense privileges are per page, so read and restore can't be split.

## 5. Then run
```powershell
.\scripts\phase0\Set-LabFirewallPolicy.ps1 -WhatIf
.\scripts\phase0\Set-LabFirewallPolicy.ps1
.\scripts\phase0\Backup-LabFirewall.ps1
```

## Lessons from OPNsense 26.7
- Filter API endpoints answer only to snake_case names (`search_rule`, `add_rule`).
- `search_rule` needs `show_all=1` to list rules created through the API.
- The savepoint and rollback API was removed. Safety now comes from never automating WAN rules, plus System, Configuration, History.
- The backup download needs Diagnostics: Configuration History, not System: Configuration: Backups.