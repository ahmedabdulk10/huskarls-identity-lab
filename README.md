# Huskarls Identity Lab

Hybrid identity build for the NorthVillage Huskarls, a fictional pro football team. One identity platform (Active Directory, Entra ID, Okta, AWS) serves seven populations across Windows and Ubuntu, with access that follows the football calendar: draft day joiners, trade movers, roster cut leavers.

Everything is built from code on a single Hyper-V host and can be rebuilt with one command.

## Two ways to read this repo
| If you hire for | Start here |
|---|---|
| IAM or Identity Engineer | [Identity view](docs/README-identity.md) |
| Systems or Infrastructure Engineer | [Systems view](docs/README-sysadmin.md) |

## Status
| Phase | Scope | Status |
|---|---|---|
| 0 | Foundation: Hyper-V network, OPNsense, segmentation, base images | In progress |
| 1 | On prem and hybrid: AD, DNS, DHCP, Entra Connect | Planned |
| 2 | Access control: Conditional Access, governance, PIM | Planned |
| 3 | Integration: SAML, OIDC, SCIM, Okta, AWS, Ubuntu, IaC | Planned |
| 4 | Defense: Sentinel, detections, attack paths | Planned |
| 5 | Capstone: merger with a team on Okta and AWS | Planned |

## Platforms
Windows Server 2025, Windows 11 Enterprise, Ubuntu Server 26.04 LTS, OPNsense, Active Directory, Entra ID, Okta, AWS IAM Identity Center

## Layout
    config/      Lab settings and firewall policy as data
    scripts/     PowerShell build scripts by phase
    templates/   Unattend and other templates
    docs/        Runbooks, decisions, incidents, diagrams, interview prep

The team, city and league are fictional. No real team or brand is represented.
