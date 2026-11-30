# Identity view: IAM and Identity Engineer

Each section fills in as its phase ships. Built sections link to code and evidence.

**Phase 0 recap:** the foundation is built: three tier segmentation behind OPNsense, firewall rules as code, a least privilege automation account, golden images and scripted VMs. All 26 segmentation tests pass. Full breakdown in the [main README](../README.md#whats-built-so-far).

## 1. Problem
The NorthVillage Huskarls have seven populations with very different identity needs, and access changes on a football schedule, not an HR one.

| Population | What makes it hard |
|---|---|
| Front office | Standard staff, but they approve most access |
| Players | Personal phones, playbook app only, offboarded within hours of a cut or trade |
| Coaches and analytics | Film and analytics data that must stay separate from medical |
| Medical and training | Injury data, strictest device rules |
| Scouts | Always traveling, risky sign ins |
| Game day and stadium staff | Seasonal, access must expire |
| League and media partners | Outside guests, scoped to the season |

The separation of duties conflict is real: coaches want injury data to plan the roster, and medical staff must protect it.

## 2. Authoritative source and lifecycle
The football calendar drives joiner, mover, leaver:

| Event | Identity action |
|---|---|
| Draft day | Batch joiners |
| Trades | Movers |
| Roster cuts | Leavers, fast offboarding |
| 90 to 53 cutdown | Access cleanup |
| Free agency | Access expires on contract end dates |

Each user's population lives in `extensionAttribute1` and drives dynamic groups. Accounts by script in Phase 1, lifecycle automation with Graph in Phase 2.

## 3. Hybrid identity architecture
*Phase 1.* AD forest `ad.huskarls.football` (a subdomain, to avoid split brain DNS with the public domain), UPN suffix `huskarls.football`, Entra Connect with password hash sync in Tier 0, hybrid joined Windows 11 clients.

## 4. Access model
*Started in Phase 0.* Least privilege is already applied to the first service account: the firewall API account has no shell and four privileges, and a 403 on the firmware API proves the rest are denied ([runbook](runbooks/opnsense-gui-bootstrap.md)). Group strategy (AGDLP on prem, dynamic groups in Entra) and RBAC come in Phases 1 and 2.

## 5. Conditional Access by population
*Phase 2.* A policy matrix per population, report only first, then enforced, tested with What If. Break glass accounts excluded and monitored.

## 6. Governance
*Phase 2.* Access packages per population with manager then resource owner approval, expiry tied to the football calendar, quarterly and monthly access reviews.

## 7. Privileged access
*Started in Phase 0.* The network already enforces the tier model: Tiers 1 and 2 reach Tier 0 only on AD ports and can't reach the firewall's admin page ([26 of 26 tests](evidence/phase0-segmentation.md)). Named admin accounts per tier and PIM with approval come in Phase 2.

## 8. App onboarding
*Phase 3.* A SAML app with claims mapping, an OIDC app with its token decoded, SCIM provisioning verified, Keycloak.

## 9. Multi cloud identity
*Phase 3.* Okta federated to Entra for one population, AWS IAM Identity Center federated from Entra with permission sets.

## 10. Workload identity
*Phase 3.* Managed identities to Azure Key Vault, GitHub Actions workload identity federation, secret rotation, a credential expiry report.

## 11. Identity threat detection
*Phase 4.* Microsoft Sentinel KQL detections (password spray, impossible travel, illicit consent, PIM anomalies), Logic Apps playbooks, ATT&CK coverage, BloodHound attack paths fixed.

## 12. Automation
*Started in Phase 0.* Everything is PowerShell driven by one config file. Graph and Terraform for Entra and Azure come in Phases 2 and 3.

## 13. Capstone
*Phase 5.* The ownership group buys a second team running on Okta and AWS, and the two identity systems get merged.

## 14. What was rejected and why

| Rejected | Chosen | Why |
|---|---|---|
| Automation running as root | A dedicated service account with four privileges | A stolen key can't take over the firewall |
| AD forest named `huskarls.football` | `ad.huskarls.football` | Avoids split brain DNS with the public domain |
| Personal email on commits | GitHub noreply address | Keeps personal data out of public history |