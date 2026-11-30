# Phase 0 segmentation test

Run 2026-11-29 19:29 from inside the test VMs over PowerShell Direct. 26 of 26 passed.

Allow means a TCP connection opened (or DNS resolved). Block means the connection timed out, which is how a firewall drop looks.
Each Block test has an Allow control from T0 proving the target was listening, so the block came from the network firewall.

| Id | From | To | Expect | Got | Result | Why |
|---|---|---|---|---|---|---|
| SEG-01 | NH-TST-T0 | 10.10.10.250:8080 | Allow | Open | PASS | Control: T0 test listener is up |
| SEG-02 | NH-TST-T0 | 10.10.20.250:445 | Allow | Open | PASS | Control: SRV file sharing is up |
| SEG-03 | NH-TST-T0 | 10.10.20.20:3389 | Allow | Open | PASS | Control: MGMT01 stand in listens on 3389 |
| SEG-04 | NH-TST-T0 | 10.10.30.250:445 | Allow | Open | PASS | Control: CLI file sharing is up |
| SEG-05 | NH-TST-T0 | 10.10.30.250:3389 | Allow | Open | PASS | Control: CLI test listener is up |
| SEG-06 | NH-TST-T0 | github.com:22 | Allow | Open | PASS | Control: external SSH answers |
| SEG-07 | NH-TST-T0 | 10.10.10.1:443 | Allow | Open | PASS | T0 can manage the firewall |
| SEG-10 | NH-TST-SRV | 10.10.10.250:389 | Allow | Open | PASS | Servers reach LDAP on T0 |
| SEG-11 | NH-TST-SRV | 10.10.10.250:445 | Allow | Open | PASS | Servers reach SMB on T0 (SYSVOL) |
| SEG-12 | NH-TST-SRV | 10.10.10.250:8080 | Block | Timeout | PASS | Non AD ports to T0 are blocked |
| SEG-13 | NH-TST-SRV | 10.10.30.250:445 | Block | Timeout | PASS | Servers cannot reach clients |
| SEG-14 | NH-TST-SRV | 10.10.30.250:3389 | Block | Timeout | PASS | Only MGMT01 may RDP to clients |
| SEG-15 | NH-TST-SRV as 10.10.20.20 | 10.10.30.250:3389 | Allow | Open | PASS | MGMT01 may RDP to clients |
| SEG-16 | NH-TST-SRV | 10.10.20.1:443 | Block | Timeout | PASS | Servers cannot reach firewall admin |
| SEG-17 | NH-TST-SRV | github.com:443 | Allow | Open | PASS | Servers have web egress |
| SEG-18 | NH-TST-SRV | github.com:22 | Block | Timeout | PASS | No egress except web |
| SEG-19 | NH-TST-SRV | 10.10.20.1 (DNS github.com) | Allow | Resolved | PASS | Servers resolve DNS through the firewall |
| SEG-20 | NH-TST-CLI | 10.10.10.250:389 | Allow | Open | PASS | Clients reach LDAP on T0 |
| SEG-21 | NH-TST-CLI | 10.10.10.250:8080 | Block | Timeout | PASS | Non AD ports to T0 are blocked |
| SEG-22 | NH-TST-CLI | 10.10.20.10:445 | Allow | Open | PASS | Clients reach file shares on FS01 |
| SEG-23 | NH-TST-CLI | 10.10.20.250:445 | Block | Timeout | PASS | SMB is allowed to FS01 only |
| SEG-24 | NH-TST-CLI | 10.10.20.20:3389 | Block | Timeout | PASS | Clients cannot RDP to servers |
| SEG-25 | NH-TST-CLI | 10.10.30.1:443 | Block | Timeout | PASS | Clients cannot reach firewall admin |
| SEG-26 | NH-TST-CLI | github.com:443 | Allow | Open | PASS | Clients have web egress |
| SEG-27 | NH-TST-CLI | github.com:22 | Block | Timeout | PASS | No egress except web |
| SEG-28 | NH-TST-CLI | 10.10.30.1 (DNS github.com) | Allow | Resolved | PASS | Clients resolve DNS through the firewall |
