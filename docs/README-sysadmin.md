# Systems view: Systems and Infrastructure Engineer

Each section fills in as its phase ships. Built sections link to code and evidence.

**Phase 0 recap:** the foundation is built: three tier segmentation behind OPNsense, firewall rules as code, a least privilege automation account, golden images and scripted VMs. All 26 segmentation tests pass. Full breakdown in the [main README](../README.md#whats-built-so-far).

## 1. Problem
A greenfield environment for a pro football team whose headcount swings with the season: 90 players in camp, 53 after cuts, seasonal game day staff and outside partners. Everything must rebuild from code on one laptop.

## 2. Host and virtualization design
*Done in Phase 0.*

| Item | Choice |
|---|---|
| Host | Laptop, 64 GB RAM, Hyper-V on Windows 11 Pro |
| VMs | Gen 2, Secure Boot, static memory, vTPM for clients |
| Base images | Server 2025 Core, Server 2025 Desktop, Windows 11 Enterprise, applied with DISM and bcdboot, read only, never booted |
| New VMs | Differencing disk on a base, answer file per VM, static IP over PowerShell Direct, a few minutes each |

Code: [New-LabBaseImage.ps1](../scripts/phase0/New-LabBaseImage.ps1), [New-LabVM.ps1](../scripts/phase0/New-LabVM.ps1), [Remove-LabVM.ps1](../scripts/phase0/Remove-LabVM.ps1)

## 3. Network
*Done in Phase 0.*

| Segment | Switch | Subnet | Holds |
|---|---|---|---|
| WAN | NH-WAN (Internal, host NAT) | 10.10.0.0/24 | Host and firewall WAN |
| T0 | NH-T0 (Private) | 10.10.10.0/24 | Domain controllers, Entra Connect |
| SRV | NH-SRV (Private) | 10.10.20.0/24 | Member servers, Ubuntu |
| CLI | NH-CLI (Private) | 10.10.30.0/24 | Windows 11 clients |

OPNsense 26.7 routes between them with default deny. The policy is 11 aliases and 14 rules in a data file, pushed through the OPNsense API by an idempotent script that never touches the management interface. All 26 segmentation tests pass, and every block is paired with a control.

Code: [New-LabNetwork.ps1](../scripts/phase0/New-LabNetwork.ps1), [firewall-policy.psd1](../config/firewall-policy.psd1), [Set-LabFirewallPolicy.ps1](../scripts/phase0/Set-LabFirewallPolicy.ps1), [Test-LabPhase0.ps1](../scripts/phase0/Test-LabPhase0.ps1). Evidence: [test results](evidence/phase0-segmentation.md). Runbooks: [console](runbooks/opnsense-console.md), [GUI bootstrap](runbooks/opnsense-gui-bootstrap.md).

## 4. Forest and domain design
*Phase 1.* Forest `ad.huskarls.football` with two DCs, OUs per population, Group Policy, delegation per tier.

## 5. DNS, DHCP and file services
*Phase 1.* AD integrated DNS, DHCP with failover and a relay on the firewall, a file server with DFS, Storage Spaces, FSRM quotas and file screens, shadow copies, AGDLP permissions, and a print server.

## 6. Linux
*Phase 3.* Ubuntu servers joined to AD with SSSD, sudo from AD groups, managed with Ansible.

## 7. Patching, backup and a tested restore
*Started in Phase 0.* The firewall config is backed up through the API to a locked folder, with retention ([Backup-LabFirewall.ps1](../scripts/phase0/Backup-LabFirewall.ps1)). WSUS, DC system state backup, AD Recycle Bin and authoritative restore come in Phase 1.

## 8. Automation
*Started in Phase 0.* One config file ([lab.psd1](../config/lab.psd1)) feeds every script. Each script is idempotent, checks prerequisites with `#Requires`, and stops on the first error. Terraform and Ansible join in Phase 3, and one command rebuilds everything at the end.

## 9. Monitoring
*Phases 1 and 4.* Windows event forwarding in Phase 1, Microsoft Sentinel in Azure in Phase 4.

## 10. Operations: incidents with root cause and fix

| Symptom | Root cause | Fix |
|---|---|---|
| Firewall booted the installer again after install | The ISO was still attached and first in boot order | Emptied the DVD drive and put the hard disk first |
| First firewall rule would have locked me out | Port 443 was in the source port field, not the destination | Moved it to the destination port, confirmed with `pfctl -sr` |
| Rules script: "Endpoint not found" | OPNsense 26.7 only accepts underscore style endpoint names | Switched to `search_rule` and `add_rule` |
| Rules script: savepoint missing | OPNsense 26.7 removed the savepoint and rollback API | Redesigned safety: the script refuses WAN rules and checks reachability after apply |
| Backup script: 403 Forbidden | The backup download needs a different privilege than expected | Granted Diagnostics: Configuration History and kept least privilege |

## 11. Hardening
*Phase 4.* BloodHound and PingCastle findings found and closed, with before and after results.

## 12. Capstone
*Phase 5.* Coexistence and migration with a second forest after the team acquisition.

## 13. What was rejected and why

| Rejected | Chosen | Why |
|---|---|---|
| External switch | Internal switch with host NAT | Keeps the lab off the home network, with one controlled exit |
| Desktop Experience everywhere | Server Core by default | Smaller attack surface, fewer patches, less RAM |
| Cloning a booted VM | Applying the WIM to a never booted base | Every VM gets its own SID with no sysprep step |
| Rollback timer for firewall changes | Never automate the management interface | The API was removed in 26.7, and this is safer anyway |
| RHEL for the Linux servers | Ubuntu Server | The skills transfer, and licensing is simpler for a lab |