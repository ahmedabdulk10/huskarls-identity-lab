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

    # Golden disks built once by New-LabBaseImage.ps1, never booted, used read only as parents
    BaseImages = @(
        @{ Name = 'WS2025-Core';    Iso = 'Server2025'; Index = 3; SizeGB = 60; Type = 'Server' }
        @{ Name = 'WS2025-Desktop'; Iso = 'Server2025'; Index = 4; SizeGB = 80; Type = 'Server' }
        @{ Name = 'W11-Ent';        Iso = 'Win11';      Index = 1; SizeGB = 80; Type = 'Client' }
    )

    # Local admin for new VMs. The password is generated into the secrets folder, never stored here.
    LocalAdmin = @{
        ClientUser   = 'labadmin'
        PasswordFile = 'C:\Lab\secrets\local-admin.txt'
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

    Firewall = @{
        VMName     = 'NH-FW01'
        Hostname   = 'nh-fw01'
        CpuInstall = 1      # 1 vCPU while installing (26.7 Hyper-V boot bug), raised to 2 after the update
        Cpu        = 2
        MemoryMB   = 4096
        DiskGB     = 40
        Url        = 'https://10.10.0.2'
        ApiKeyFile = 'C:\Lab\secrets\opnsense-apikey.txt'
        # Static MACs so each NIC is easy to spot in the OPNsense console. 4E48 is "NH" in hex.
        Nics = @(
            @{ Name = 'WAN'; Switch = 'NH-WAN'; Mac = '00155D4E4801'; OpnIf = 'wan';  Address = '10.10.0.2/24' }
            @{ Name = 'T0';  Switch = 'NH-T0';  Mac = '00155D4E4810'; OpnIf = 'lan';  Address = '10.10.10.1/24' }
            @{ Name = 'SRV'; Switch = 'NH-SRV'; Mac = '00155D4E4820'; OpnIf = 'opt1'; Address = '10.10.20.1/24' }
            @{ Name = 'CLI'; Switch = 'NH-CLI'; Mac = '00155D4E4830'; OpnIf = 'opt2'; Address = '10.10.30.1/24' }
        )
    }
}