# NorthVillage Huskarls lab: single source of truth.
# Every script reads this file. Change values here, never inside a script.
@{
    Lab = @{
        Name     = 'NorthVillage Huskarls'
        Prefix   = 'NH'
        TimeZone = 'Central Standard Time'
        Locale   = 'en-US'
    }

    # Lab data lives outside the repo and is never committed
    Paths = @{
        Root    = 'C:\Lab'
        Iso     = 'C:\Lab\ISO'
        Base    = 'C:\Lab\Base'
        VMs     = 'C:\Lab\VMs'
        Secrets = 'C:\Lab\secrets'
        Backups = 'C:\Lab\backups'
    }

    Iso = @{
        Server2025 = 'WS2025.iso'
        Win11      = 'W11ENT.iso'
        OPNsense   = 'OPNsense.iso'
        Ubuntu     = 'Ubuntu2604.iso'
    }

    Domain = @{
        Fqdn      = 'ad.huskarls.football'
        NetBIOS   = 'HUSKARLS'
        UpnSuffix = 'huskarls.football'
    }

    Network = @{
        NatName  = 'NH-WAN-NAT'
        Segments = @(
            @{ Name = 'WAN'; Switch = 'NH-WAN'; Type = 'Internal'; Subnet = '10.10.0.0/24';  Prefix = 24; Gateway = '10.10.0.1';  HostIP = '10.10.0.1'; FirewallIP = '10.10.0.2'; Purpose = 'Transit between host NAT and firewall' }
            @{ Name = 'T0';  Switch = 'NH-T0';  Type = 'Private';  Subnet = '10.10.10.0/24'; Prefix = 24; Gateway = '10.10.10.1'; Purpose = 'Tier 0: domain controllers and Entra Connect' }
            @{ Name = 'SRV'; Switch = 'NH-SRV'; Type = 'Private';  Subnet = '10.10.20.0/24'; Prefix = 24; Gateway = '10.10.20.1'; Purpose = 'Tier 1: member servers and Ubuntu' }
            @{ Name = 'CLI'; Switch = 'NH-CLI'; Type = 'Private';  Subnet = '10.10.30.0/24'; Prefix = 24; Gateway = '10.10.30.1'; Purpose = 'Tier 2: Windows 11 clients' }
        )
    }
}
