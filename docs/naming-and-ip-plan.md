# Naming and IP plan

Decided before anything is built. Every script reads the same values from config/lab.psd1.

## Identity
| Item | Value |
|---|---|
| Public domain (Entra, UPN suffix) | huskarls.football |
| AD forest and domain | ad.huskarls.football |
| NetBIOS name | HUSKARLS |
| User sign in | first.last@huskarls.football |

## Network segments
| Segment | Switch | Subnet | Gateway | Purpose |
|---|---|---|---|---|
| WAN | NH-WAN (internal, NAT) | 10.10.0.0/24 | 10.10.0.1 (host) | Transit between host NAT and firewall |
| Tier 0 | NH-T0 (private) | 10.10.10.0/24 | 10.10.10.1 | Domain controllers, Entra Connect |
| Servers | NH-SRV (private) | 10.10.20.0/24 | 10.10.20.1 | Tier 1 member servers, Ubuntu |
| Clients | NH-CLI (private) | 10.10.30.0/24 | 10.10.30.1 | Tier 2 Windows 11 clients |
| Reserved | none | 10.20.0.0/16 | none | Phase 5 acquired team |

## Address assignments
| Name | Role | IP |
|---|---|---|
| BaytUmari | Hyper-V host (vEthernet NH-WAN) | 10.10.0.1 |
| NH-FW01 | OPNsense WAN | 10.10.0.2 |
| NH-FW01 | OPNsense gateway on each inside segment | 10.10.x.1 |
| NH-DC01 | Domain controller, DNS, DHCP | 10.10.10.10 |
| NH-DC02 | Domain controller, DNS, DHCP failover | 10.10.10.11 |
| NH-SYNC01 | Entra Connect | 10.10.10.20 |
| NH-FS01 | File server, DFS | 10.10.20.10 |
| NH-MGMT01 | Tier 1 management server | 10.10.20.20 |
| NH-LNX01 | Ubuntu server, AD joined | 10.10.20.50 |
| NH-KC01 | Ubuntu server, Keycloak | 10.10.20.60 |
| NH-WS001 and up | Windows 11 clients | DHCP |
| NH-TST-T0 / SRV / CLI | Segmentation test VMs (temporary) | 10.10.x.250 |

## Ranges inside each /24
| Range | Use |
|---|---|
| .1 | Firewall gateway |
| .10 to .49 | Windows servers (static) |
| .50 to .99 | Linux servers (static) |
| .100 to .199 | DHCP scope (Clients segment only) |
| .200 to .249 | Reserved |
| .250 to .254 | Test VMs |

## Naming conventions
| Object | Pattern | Example |
|---|---|---|
| Servers and VMs | NH-ROLE## | NH-DC01 |
| Clients | NH-WS### | NH-WS001 |
| Hyper-V switches | NH-SEGMENT | NH-SRV |
| Users | first.last | jordan.reyes |
| Admin accounts (per tier) | tN.first.last | t0.jordan.reyes |
| Service accounts | svc.app | svc.entraconnect |
| Group managed service accounts | gmsa.app | gmsa.sql |
| Security groups | SG_TYPE_Name | SG_POP_Players |
| GPOs | NH_SCOPE_Purpose | NH_T0_LogonRestrictions |

## Populations (extensionAttribute1)
| Value | Population |
|---|---|
| FrontOffice | Front office and business operations |
| Players | Active roster and practice squad |
| CoachingAnalytics | Coaches and analytics |
| MedicalTraining | Medical and training staff |
| Scouts | College and pro scouts |
| GameDayStaff | Game day and stadium staff |
| Partners | League and media partners (Entra B2B guests, not in AD) |

## Rules
1. The AD forest lives on a subdomain (ad.huskarls.football) so internal DNS never collides with public DNS.
2. No lab subnet overlaps 192.168.0.0/16, so the home network never conflicts.
3. Every admin is a separate named account per tier. No shared admin accounts.