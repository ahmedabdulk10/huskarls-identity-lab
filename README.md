# Huskarls Identity Lab

A hybrid identity and Windows infrastructure lab for the **NorthVillage Huskarls**, a fictional pro football team. Built on one Hyper-V laptop, rebuilt from code, and tested with evidence.

The football calendar drives the identity story: draft day brings joiners, trades are movers, roster cuts are leavers, the 90 to 53 cutdown is an access cleanup, and free agency is access expiration.

## Two ways to read this repo

I'm aiming for two kinds of roles: identity engineering and Windows systems engineering, on the way to cloud security. They aren't separate skills. Identity runs on infrastructure: Conditional Access means little if the domain controllers behind it are exposed, and a firewall means little if every admin account can log in everywhere. So this is one lab told two ways. The identity view follows users, access and risk. The systems view follows the servers and network, and how they're built, patched, backed up and fixed.

| You are hiring for | Start here |
|---|---|
| IAM or Identity Engineer | [Identity view](docs/README-identity.md) |
| Systems or Infrastructure Engineer | [Systems view](docs/README-sysadmin.md) |

## Status

| Phase | Scope | Status |
|---|---|---|
| 0. Foundation | Hyper-V network, OPNsense firewall, three tier segmentation, golden images, VM provisioning | **Done** ([26 of 26 tests](docs/evidence/phase0-segmentation.md)) |
| 1. On prem and hybrid | AD DS, DNS, DHCP, Group Policy, file server and storage, AD CS, backup and DR, WSUS, Entra Connect | Next |
| 2. Access control and endpoints | Conditional Access, PIM, access packages, admin tiers, LAPS, Intune, Defender for Endpoint, ConfigMgr | Planned |
| 3. Integration | SAML, OIDC, SCIM, Okta, AWS, Azure (Key Vault, managed identities, a Linux VM with Entra login), AD FS, Linux domain join, Terraform | Planned |
| 4. Defense | Microsoft Sentinel in Azure with KQL detections and Logic Apps playbooks, BloodHound attack paths found and fixed | Planned |
| 5. Capstone | Merging an acquired team's Okta and AWS identity | Planned |

## What's built so far

### Prereqs: the groundwork

| What | Why it matters |
|---|---|
| Virtualization host | One laptop runs the firewall, servers and clients side by side on Hyper-V |
| Tooling | Git tracks every change, PowerShell 7 automates, VS Code to write it all, WSL with Ubuntu for Linux tooling later |
| Verified ISOs | Every download was checked against the vendor's published SHA256 hash, so nothing corrupted or tampered with gets installed |
| Secrets handling | Passwords and API keys live in a locked folder outside the repo, and a `.gitignore` blocks keys and disk images |
| GitHub over SSH | SSH keys instead of passwords, and commits use a private noreply email |
| A real domain | `huskarls.football` for Entra ID, with the AD forest on the subdomain `ad.huskarls.football` |

### Phase 0: the foundation

| What | How | Code |
|---|---|---|
| Network segmentation | OPNsense splits the lab into Tier 0 (domain controllers), Tier 1 (servers) and Tier 2 (clients). A compromised laptop can't reach a domain controller. | [New-LabNetwork.ps1](scripts/phase0/New-LabNetwork.ps1), [New-LabFirewallVM.ps1](scripts/phase0/New-LabFirewallVM.ps1) |
| Default deny | Nothing crosses tiers unless a rule allows it: AD ports to Tier 0, file shares to FS01, web out, and everything else blocked and logged | [firewall-policy.psd1](config/firewall-policy.psd1) |
| Firewall rules as code | 11 aliases and 14 rules in Git, pushed through the OPNsense API. Idempotent, previewed with WhatIf, and never touches the management interface. | [Set-LabFirewallPolicy.ps1](scripts/phase0/Set-LabFirewallPolicy.ps1) |
| Least privilege automation | A dedicated service account with four privileges. Anything else returns 403. | [GUI bootstrap runbook](docs/runbooks/opnsense-gui-bootstrap.md) |
| Config backup | The firewall config is pulled through the API into a locked folder, newest 30 kept | [Backup-LabFirewall.ps1](scripts/phase0/Backup-LabFirewall.ps1) |
| Golden images | Server 2025 Core, Server 2025 Desktop and Windows 11 Enterprise, applied straight from the ISOs, read only, never booted | [New-LabBaseImage.ps1](scripts/phase0/New-LabBaseImage.ps1) |
| VM provisioning | Differencing disk, answer file per VM, Secure Boot, vTPM for clients, static IP over PowerShell Direct. A new VM is ready in minutes. | [New-LabVM.ps1](scripts/phase0/New-LabVM.ps1), [templates](templates) |
| Proof | 26 tests from inside each tier, every block paired with an allow control. **26 of 26 pass.** | [Test-LabPhase0.ps1](scripts/phase0/Test-LabPhase0.ps1), [results](docs/evidence/phase0-segmentation.md) |

## Architecture (Phase 0)

```mermaid
flowchart LR
    NET((Internet)) --- HR[Home router]
    HR --- NAT
    subgraph HOST[Hyper-V host]
        NAT[NH-WAN-NAT<br/>10.10.0.1]
    end
    NAT ---|NH-WAN 10.10.0.0/24| FW{{NH-FW01 OPNsense<br/>10.10.0.2}}
    FW ---|NH-T0| T0[Tier 0<br/>10.10.10.0/24<br/>DCs, Entra Connect]
    FW ---|NH-SRV| SRV[Tier 1<br/>10.10.20.0/24<br/>member servers, Ubuntu]
    FW ---|NH-CLI| CLI[Tier 2<br/>10.10.30.0/24<br/>Windows 11 clients]
```

| From | Allowed | Everything else |
|---|---|---|
| T0 | anything | n/a |
| SRV | DNS and ping to the firewall, AD ports to T0, MGMT01 manages clients (RDP, WinRM), web out | blocked and logged |
| CLI | DNS and ping to the firewall, AD ports to T0, SMB to FS01, web out | blocked and logged |

## Rebuild Phase 0

Elevated PowerShell 7, from the repo root. The firewall's manual steps are in [the console runbook](docs/runbooks/opnsense-console.md) and [the GUI bootstrap runbook](docs/runbooks/opnsense-gui-bootstrap.md).

```powershell
.\scripts\phase0\New-LabNetwork.ps1          # Hyper-V switches and NAT
.\scripts\phase0\New-LabFirewallVM.ps1       # OPNsense VM, then the two runbooks
.\scripts\phase0\Set-LabFirewallPolicy.ps1   # aliases and rules through the API
.\scripts\phase0\New-LabBaseImage.ps1        # golden disks from the ISOs
.\scripts\phase0\New-LabVM.ps1 -Name NH-TST-T0  -Image WS2025-Core -Segment T0  -IPAddress 10.10.10.250
.\scripts\phase0\New-LabVM.ps1 -Name NH-TST-SRV -Image WS2025-Core -Segment SRV -IPAddress 10.10.20.250
.\scripts\phase0\New-LabVM.ps1 -Name NH-TST-CLI -Image W11-Ent     -Segment CLI -IPAddress 10.10.30.250 -MemoryMB 4096
.\scripts\phase0\Test-LabPhase0.ps1          # 26 segmentation tests, evidence to docs/evidence
```

## Layout

```
config/      lab settings, firewall policy, test matrix (data only)
scripts/     one folder per phase
templates/   Windows answer files
docs/        identity and systems views, runbooks, evidence, diagrams
```

## Platforms

Windows Server 2025, Windows 11 Enterprise, Ubuntu Server 26.04 LTS, OPNsense 26.7, Hyper-V, Active Directory, Entra ID, Microsoft Azure (Key Vault, Sentinel, Logic Apps), Okta, AWS IAM Identity Center.

## About

Built by Ahmed Abdulkadir. The NorthVillage Huskarls, the city of NorthVillage and every person in this lab are fictional. No real team, league or brand is represented.