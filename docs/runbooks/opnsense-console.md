# NH-FW01 console setup (Phase 0, step 5)

Done on the OPNsense console because the API can't be reached until the interfaces have IPs.

## 1. Assign interfaces by MAC (option 1)
| OPNsense | Device | MAC | Hyper-V switch |
|---|---|---|---|
| WAN | hn0 | 00:15:5d:4e:48:01 | NH-WAN |
| LAN | hn1 | 00:15:5d:4e:48:10 | NH-T0 |
| OPT1 | hn2 | 00:15:5d:4e:48:20 | NH-SRV |
| OPT2 | hn3 | 00:15:5d:4e:48:30 | NH-CLI |

No VLANs, no LAGG. The installer guessed LAN as hn0 and WAN as hn1, so always match by MAC.

## 2. Set addresses (option 2)
| Interface | IPv4 | Upstream gateway | DHCP server | IPv6 |
|---|---|---|---|---|
| WAN | 10.10.0.2/24 | 10.10.0.1 (host NAT), DNS 1.1.1.1 | off | none |
| LAN (T0) | 10.10.10.1/24 | none | off | none |
| OPT1 (SRV) | 10.10.20.1/24 | none | off | none |
| OPT2 (CLI) | 10.10.30.1/24 | none | off | none |

## 3. Verify egress (option 7)
Ping 1.1.1.1. Expect 0% packet loss.

## 4. Update, then raise the CPU
1. Option 12 until no updates remain. Result: 26.7.10.
2. On the host, from the repo folder:

```powershell
Stop-VM -Name NH-FW01
Set-VMProcessor -VMName NH-FW01 -Count (Import-PowerShellDataFile config\lab.psd1).Firewall.Cpu
Start-VM -Name NH-FW01
```

The 26.7 base release hangs at boot on Hyper-V with more than one vCPU. Fixed in 26.7.7, so update before raising the CPU.