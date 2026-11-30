# Phase 0 segmentation tests. Run by scripts\phase0\Test-LabPhase0.ps1.
# Every Block test has an Allow control from T0 (which may reach anything) to the same target,
# proving it is listening. So a Block result can only come from the network firewall.
@{
    Vms = @(
        @{ Name = 'NH-TST-T0';  Image = 'WS2025-Core'; IP = '10.10.10.250' }
        # Extra IPs let this VM stand in for FS01 (.10) and MGMT01 (.20)
        @{ Name = 'NH-TST-SRV'; Image = 'WS2025-Core'; IP = '10.10.20.250'; ExtraIPs = @('10.10.20.10', '10.10.20.20') }
        @{ Name = 'NH-TST-CLI'; Image = 'W11-Ent';     IP = '10.10.30.250' }
    )

    ListenPorts  = @(389, 3389, 8080)   # test listeners on every test VM. SMB 445 already listens on Windows.
    ExternalHost = 'github.com'         # answers on 443 and 22. Resolved on the host at test time (EXTERNAL).

    Tests = @(
        # Controls from T0: prove each target a Block test relies on is listening
        @{ Id = 'SEG-01'; From = 'NH-TST-T0';  To = '10.10.10.250'; Port = 8080; Expect = 'Allow'; Why = 'Control: T0 test listener is up' }
        @{ Id = 'SEG-02'; From = 'NH-TST-T0';  To = '10.10.20.250'; Port = 445;  Expect = 'Allow'; Why = 'Control: SRV file sharing is up' }
        @{ Id = 'SEG-03'; From = 'NH-TST-T0';  To = '10.10.20.20';  Port = 3389; Expect = 'Allow'; Why = 'Control: MGMT01 stand in listens on 3389' }
        @{ Id = 'SEG-04'; From = 'NH-TST-T0';  To = '10.10.30.250'; Port = 445;  Expect = 'Allow'; Why = 'Control: CLI file sharing is up' }
        @{ Id = 'SEG-05'; From = 'NH-TST-T0';  To = '10.10.30.250'; Port = 3389; Expect = 'Allow'; Why = 'Control: CLI test listener is up' }
        @{ Id = 'SEG-06'; From = 'NH-TST-T0';  To = 'EXTERNAL';     Port = 22;   Expect = 'Allow'; Why = 'Control: external SSH answers' }
        @{ Id = 'SEG-07'; From = 'NH-TST-T0';  To = '10.10.10.1';   Port = 443;  Expect = 'Allow'; Why = 'T0 can manage the firewall' }

        # Servers (SRV)
        @{ Id = 'SEG-10'; From = 'NH-TST-SRV'; To = '10.10.10.250'; Port = 389;  Expect = 'Allow'; Why = 'Servers reach LDAP on T0' }
        @{ Id = 'SEG-11'; From = 'NH-TST-SRV'; To = '10.10.10.250'; Port = 445;  Expect = 'Allow'; Why = 'Servers reach SMB on T0 (SYSVOL)' }
        @{ Id = 'SEG-12'; From = 'NH-TST-SRV'; To = '10.10.10.250'; Port = 8080; Expect = 'Block'; Why = 'Non AD ports to T0 are blocked' }
        @{ Id = 'SEG-13'; From = 'NH-TST-SRV'; To = '10.10.30.250'; Port = 445;  Expect = 'Block'; Why = 'Servers cannot reach clients' }
        @{ Id = 'SEG-14'; From = 'NH-TST-SRV'; To = '10.10.30.250'; Port = 3389; Expect = 'Block'; Why = 'Only MGMT01 may RDP to clients' }
        @{ Id = 'SEG-15'; From = 'NH-TST-SRV'; Source = '10.10.20.20'; To = '10.10.30.250'; Port = 3389; Expect = 'Allow'; Why = 'MGMT01 may RDP to clients' }
        @{ Id = 'SEG-16'; From = 'NH-TST-SRV'; To = '10.10.20.1';   Port = 443;  Expect = 'Block'; Why = 'Servers cannot reach firewall admin' }
        @{ Id = 'SEG-17'; From = 'NH-TST-SRV'; To = 'EXTERNAL';     Port = 443;  Expect = 'Allow'; Why = 'Servers have web egress' }
        @{ Id = 'SEG-18'; From = 'NH-TST-SRV'; To = 'EXTERNAL';     Port = 22;   Expect = 'Block'; Why = 'No egress except web' }
        @{ Id = 'SEG-19'; From = 'NH-TST-SRV'; Type = 'Dns'; To = '10.10.20.1'; Expect = 'Allow'; Why = 'Servers resolve DNS through the firewall' }

        # Clients (CLI)
        @{ Id = 'SEG-20'; From = 'NH-TST-CLI'; To = '10.10.10.250'; Port = 389;  Expect = 'Allow'; Why = 'Clients reach LDAP on T0' }
        @{ Id = 'SEG-21'; From = 'NH-TST-CLI'; To = '10.10.10.250'; Port = 8080; Expect = 'Block'; Why = 'Non AD ports to T0 are blocked' }
        @{ Id = 'SEG-22'; From = 'NH-TST-CLI'; To = '10.10.20.10';  Port = 445;  Expect = 'Allow'; Why = 'Clients reach file shares on FS01' }
        @{ Id = 'SEG-23'; From = 'NH-TST-CLI'; To = '10.10.20.250'; Port = 445;  Expect = 'Block'; Why = 'SMB is allowed to FS01 only' }
        @{ Id = 'SEG-24'; From = 'NH-TST-CLI'; To = '10.10.20.20';  Port = 3389; Expect = 'Block'; Why = 'Clients cannot RDP to servers' }
        @{ Id = 'SEG-25'; From = 'NH-TST-CLI'; To = '10.10.30.1';   Port = 443;  Expect = 'Block'; Why = 'Clients cannot reach firewall admin' }
        @{ Id = 'SEG-26'; From = 'NH-TST-CLI'; To = 'EXTERNAL';     Port = 443;  Expect = 'Allow'; Why = 'Clients have web egress' }
        @{ Id = 'SEG-27'; From = 'NH-TST-CLI'; To = 'EXTERNAL';     Port = 22;   Expect = 'Block'; Why = 'No egress except web' }
        @{ Id = 'SEG-28'; From = 'NH-TST-CLI'; Type = 'Dns'; To = '10.10.30.1'; Expect = 'Allow'; Why = 'Clients resolve DNS through the firewall' }
    )
}