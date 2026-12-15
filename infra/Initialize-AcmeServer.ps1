<#  Run on each Windows instance after its adapters are renamed "VPC" and "Public"
    and the VPC adapter has its IP.  #>
param(
    [string]   $NewName,
    [string[]] $DnsServers     # e.g. 10.10.10.10,10.10.10.11. Omit on DC01 until it's a DC.
)
$ErrorActionPreference = 'Stop'   # never reboot a half-locked-down server

# VPC adapter: Vultr recommends an MTU of 1450 on VPC networks
Set-NetIPInterface -InterfaceAlias 'VPC' -NlMtuBytes 1450

# Prefer the VPC adapter (lower metric wins), so the server's own name resolves to its VPC address first.
# Without this, DHCP failover listened on the public IP. Internet traffic still uses Public (only default gateway).
Set-NetIPInterface -InterfaceAlias 'VPC'    -AddressFamily IPv4 -InterfaceMetric 5
Set-NetIPInterface -InterfaceAlias 'Public' -AddressFamily IPv4 -InterfaceMetric 50

# Public adapter is for outbound traffic only: never register it in DNS, never serve files on it, no NetBIOS
Set-DnsClient -InterfaceAlias 'Public' -RegisterThisConnectionsAddress $false
Disable-NetAdapterBinding -Name 'Public' -ComponentID 'ms_server'
$pub = Get-CimInstance Win32_NetworkAdapterConfiguration -Filter "InterfaceIndex = $((Get-NetAdapter -Name 'Public').ifIndex)"
Invoke-CimMethod -InputObject $pub -MethodName SetTcpipNetbios -Arguments @{ TcpipNetbiosOptions = [uint32]2 } | Out-Null

# Both adapters must use the domain controllers for DNS, or domain lookups leak to Vultr's resolver and fail
if ($DnsServers) { Set-DnsClientServerAddress -InterfaceAlias 'VPC','Public' -ServerAddresses $DnsServers }

# Host firewall (defense in depth): allow RDP and ping only from inside the VPC.
# The Vultr firewall group should already block the public IP, but Phase 1 testing showed
# RDP reachable on DC01's public IP while fw-private was attached. VPN users still get in,
# because GW01 NATs tunnel traffic onto the VPC (it arrives from GW01's 10.10.10.x address).
$LabSubnet = '10.10.10.0/24'
Get-NetFirewallPortFilter -Protocol TCP | Where-Object LocalPort -eq 3389 |
    Get-NetFirewallRule | Where-Object { $_.Direction -eq 'Inbound' -and $_.Enabled -eq 'True' } |
    Set-NetFirewallRule -RemoteAddress $LabSubnet
Set-NetFirewallRule -Name 'FPS-ICMP4-ERQ-In' -RemoteAddress $LabSubnet
Enable-NetFirewallRule -Name 'FPS-ICMP4-ERQ-In'

# Block all new inbound connections on the Public adapter. Block rules override allow rules, so this also
# covers rules that Windows adds later (promoting a DC opens Kerberos, LDAP and Global Catalog to any source).
# UDP 68 and 546 stay open so the adapter can renew its address by DHCP.
$blocks = @(
    @{ DisplayName = 'ACME - Block inbound TCP on Public'; Protocol = 'TCP' }
    @{ DisplayName = 'ACME - Block inbound UDP on Public'; Protocol = 'UDP'; LocalPort = '1-67', '69-545', '547-65535' }
    @{ DisplayName = 'ACME - Block ping on Public';        Protocol = 'ICMPv4'; IcmpType = 8 }
)
foreach ($rule in $blocks) {
    if (-not (Get-NetFirewallRule -DisplayName $rule.DisplayName -ErrorAction SilentlyContinue)) {
        New-NetFirewallRule @rule -Direction Inbound -InterfaceAlias 'Public' -Action Block | Out-Null
    } else {
        Enable-NetFirewallRule -DisplayName $rule.DisplayName
    }
}

if ($NewName -and $env:COMPUTERNAME -ne $NewName) { Rename-Computer -NewName $NewName -Restart }
