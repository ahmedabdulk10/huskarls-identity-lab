# NH-FW01 firewall policy. Applied by scripts\phase0\Set-LabFirewallPolicy.ps1 through the OPNsense API.
# The script owns every rule whose description starts with 'NH '. It never touches other rules:
#   the manual BOOTSTRAP rule on WAN, and the default allow LAN to any rules that cover T0.
# Order inside each segment: specific allows, then block other private traffic (logged), then web egress.
@{
    Aliases = @(
        # Networks (must match config\lab.psd1)
        @{ Name = 'NET_T0';       Type = 'network'; Content = @('10.10.10.0/24');                               Description = 'Tier 0: domain controllers' }
        @{ Name = 'NET_SRV';      Type = 'network'; Content = @('10.10.20.0/24');                               Description = 'Tier 1: servers' }
        @{ Name = 'NET_CLI';      Type = 'network'; Content = @('10.10.30.0/24');                               Description = 'Tier 2: clients' }
        @{ Name = 'NET_PRIVATE';  Type = 'network'; Content = @('10.0.0.0/8', '172.16.0.0/12', '192.168.0.0/16'); Description = 'All private (RFC1918) space' }
        # Hosts
        @{ Name = 'FW_GATEWAYS';  Type = 'host';    Content = @('10.10.10.1', '10.10.20.1', '10.10.30.1');      Description = 'Firewall inside addresses' }
        @{ Name = 'HOST_FS01';    Type = 'host';    Content = @('10.10.20.10');                                 Description = 'NH-FS01 file server' }
        @{ Name = 'HOST_MGMT01';  Type = 'host';    Content = @('10.10.20.20');                                 Description = 'NH-MGMT01 Tier 1 management' }
        # Ports
        @{ Name = 'PORTS_AD_TCP'; Type = 'port';    Content = @('53', '88', '135', '389', '445', '464', '636', '3268', '3269', '9389', '49152:65535'); Description = 'AD client to DC, TCP' }
        @{ Name = 'PORTS_AD_UDP'; Type = 'port';    Content = @('53', '88', '123', '389', '464');               Description = 'AD client to DC, UDP' }
        @{ Name = 'PORTS_WEB';    Type = 'port';    Content = @('80', '443');                                   Description = 'Web egress' }
        @{ Name = 'PORTS_MGMT';   Type = 'port';    Content = @('3389', '5985', '5986');                        Description = 'RDP and WinRM' }
    )

    Rules = @(
        # Servers (SRV)
        @{ Seq = 200; Segment = 'SRV'; Action = 'pass';  Protocol = 'TCP/UDP'; Source = 'NET_SRV';     Destination = 'FW_GATEWAYS'; Port = '53';           Log = $false; Description = 'NH SRV DNS to firewall' }
        @{ Seq = 205; Segment = 'SRV'; Action = 'pass';  Protocol = 'ICMP';    Source = 'NET_SRV';     Destination = 'FW_GATEWAYS';                        Log = $false; Description = 'NH SRV ping firewall' }
        @{ Seq = 210; Segment = 'SRV'; Action = 'pass';  Protocol = 'TCP';     Source = 'NET_SRV';     Destination = 'NET_T0';      Port = 'PORTS_AD_TCP'; Log = $false; Description = 'NH SRV AD TCP to T0' }
        @{ Seq = 220; Segment = 'SRV'; Action = 'pass';  Protocol = 'UDP';     Source = 'NET_SRV';     Destination = 'NET_T0';      Port = 'PORTS_AD_UDP'; Log = $false; Description = 'NH SRV AD UDP to T0' }
        @{ Seq = 230; Segment = 'SRV'; Action = 'pass';  Protocol = 'TCP';     Source = 'HOST_MGMT01'; Destination = 'NET_CLI';     Port = 'PORTS_MGMT';   Log = $true;  Description = 'NH SRV MGMT01 manages clients' }
        @{ Seq = 290; Segment = 'SRV'; Action = 'block'; Protocol = 'any';     Source = 'NET_SRV';     Destination = 'NET_PRIVATE';                        Log = $true;  Description = 'NH SRV block other private' }
        @{ Seq = 299; Segment = 'SRV'; Action = 'pass';  Protocol = 'TCP';     Source = 'NET_SRV';     Destination = 'any';         Port = 'PORTS_WEB';    Log = $false; Description = 'NH SRV web egress' }

        # Clients (CLI)
        @{ Seq = 300; Segment = 'CLI'; Action = 'pass';  Protocol = 'TCP/UDP'; Source = 'NET_CLI';     Destination = 'FW_GATEWAYS'; Port = '53';           Log = $false; Description = 'NH CLI DNS to firewall' }
        @{ Seq = 305; Segment = 'CLI'; Action = 'pass';  Protocol = 'ICMP';    Source = 'NET_CLI';     Destination = 'FW_GATEWAYS';                        Log = $false; Description = 'NH CLI ping firewall' }
        @{ Seq = 310; Segment = 'CLI'; Action = 'pass';  Protocol = 'TCP';     Source = 'NET_CLI';     Destination = 'NET_T0';      Port = 'PORTS_AD_TCP'; Log = $false; Description = 'NH CLI AD TCP to T0' }
        @{ Seq = 320; Segment = 'CLI'; Action = 'pass';  Protocol = 'UDP';     Source = 'NET_CLI';     Destination = 'NET_T0';      Port = 'PORTS_AD_UDP'; Log = $false; Description = 'NH CLI AD UDP to T0' }
        @{ Seq = 330; Segment = 'CLI'; Action = 'pass';  Protocol = 'TCP';     Source = 'NET_CLI';     Destination = 'HOST_FS01';   Port = '445';          Log = $false; Description = 'NH CLI SMB to FS01' }
        @{ Seq = 390; Segment = 'CLI'; Action = 'block'; Protocol = 'any';     Source = 'NET_CLI';     Destination = 'NET_PRIVATE';                        Log = $true;  Description = 'NH CLI block other private' }
        @{ Seq = 399; Segment = 'CLI'; Action = 'pass';  Protocol = 'TCP';     Source = 'NET_CLI';     Destination = 'any';         Port = 'PORTS_WEB';    Log = $false; Description = 'NH CLI web egress' }
    )
}