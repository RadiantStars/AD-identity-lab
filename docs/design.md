# Acme Corp Identity Lab: Design Document

| | |
|---|---|
| **Author** | Kai Adams |
| **Created** | 2026-12-03 |
| **Last updated** | 2026-12-07 |
| **Status** | Phase 3 complete: two domain controllers with replication and DHCP failover. Next: Phase 4, OU design and delegation. |

## 1. Purpose

This document is the design reference for the Acme Corp Identity Lab. The lab is a cloud-hosted enterprise Active Directory environment on Vultr. It covers automated user lifecycle management, Group Policy hardening, SIEM monitoring and help desk operations. The document records the network and instance layout, naming conventions, cost plan, and the reasoning behind each design decision. It is kept up to date as the environment is deployed.

**Design principle:** No Windows server accepts connections from the internet. All administrative access goes through a single WireGuard VPN gateway.

---

## 2. Architecture

### 2.1 Target architecture (all phases)

![Architecture diagram](screenshots/phase00-architecture-diagram.png)

Editable source: [`diagrams/phase00-architecture-diagram.drawio`](diagrams/phase00-architecture-diagram.drawio).

**Access path:** Admin laptop → WireGuard tunnel → GW01 → NAT onto the VPC → internal servers. GW01 masquerades tunnel traffic onto the VPC, so the Windows servers see it coming from GW01's VPC address and need no extra routes.

### 2.2 Current state (end of Phase 1)

![Network at the end of Phase 1](screenshots/phase01-network-diagram.png)

Editable source: [`diagrams/phase01-network-diagram.drawio`](diagrams/phase01-network-diagram.drawio).

**Changes since this diagram (end of Phase 3):** DC01 is now a domain controller running DNS and DHCP (4.7), and DC02 has been added at `10.10.10.11` as a second domain controller with DHCP failover (4.8). DC02 is reached over the same VPN path as DC01. The diagram has not yet been redrawn.

---

## 3. Instances

| Host | Role | Vultr image | Plan (vCPU / RAM) | VPC IP | Runs during | Status |
|---|---|---|---|---|---|---|
| GW01 | WireGuard VPN gateway | Ubuntu 24.04 LTS | 1 / 1 GB | 10.10.10.3 (Vultr-assigned) | Phases 1–13 | **Running** since 2026-12-03 |
| DC01 | DC, Global Catalog, DNS, DHCP, all FSMO roles, NTP source | Windows Server 2025 Standard | 2 / 4 GB | 10.10.10.10 (static) | Phases 1–13 | **Running** since 2026-12-04; promoted to domain controller 2026-12-06 |
| DC02 | DC, Global Catalog, DNS, DHCP failover | Windows Server 2025 Core | 1 / 2 GB | 10.10.10.11 (static) | Phases 3–13 | **Running** since 2026-12-06; promoted to domain controller 2026-12-07 |
| FS01 | File server, FSRM, scheduled reports | Windows Server 2025 Standard | 1 / 2 GB + Block Storage | 10.10.10.20 (static) | Phases 5–13 | Planned |
| CL01 | Standard user workstation | Windows Server 2025 Standard | 1 / 2 GB | DHCP (.100–.200) | Phases 5–13 | Planned |
| CL02 | IT / help desk workstation + RSAT | Windows Server 2025 Standard | 1 / 2 GB | DHCP (.100–.200) | Phases 5–13 | Planned |
| SIEM01 | Wazuh all-in-one SIEM | Ubuntu 24.04 LTS | 4 / 8 GB | Vultr-assigned | Phases 9–12 | Planned |

All instances use Vultr **Cloud Compute, Shared CPU, Regular Performance** plans in the **Toronto** region, which offers Block Storage. Vultr Automatic Backups are **disabled** on all instances (see D19); recovery relies on manual snapshots at milestones. CL02 is {included / skipped to reduce cost, with its tasks done on CL01}.

---

## 4. Network design

### 4.1 Address plan

| Network | Range | Notes |
|---|---|---|
| VPC (`acme-vpc`) | 10.10.10.0/24 | Private network for all lab hosts; Vultr provides no DHCP |
| VPN tunnel | 10.99.0.0/24 | GW01 = 10.99.0.1, admin laptop = 10.99.0.2 |
| GW01 VPC address | 10.10.10.3 | Vultr-assigned; source address of all NATed VPN traffic |
| Static servers | 10.10.10.10 – 10.10.10.99 | DCs and member servers |
| DHCP scope `ACME-VPC` | 10.10.10.100 – 10.10.10.200 | 8-day lease, served by DC01 and DC02 (50/50 load-balanced failover) |

**Finding (Phase 1):** The VPC **does not enforce Vultr-assigned IPs**. DC01 was given the self-chosen address `10.10.10.10` instead of its Vultr-assigned one, and it is reachable at that address over the VPN. The plan's static scheme (`.10`, `.11`, `.20`) is therefore kept.

### 4.2 IP record

Public IPs are **not recorded in this repository**. They are kept in the private lab journal and are blurred in every published screenshot.

| Host | VPC IP | Public IP | Deployed | Destroyed |
|---|---|---|---|---|
| GW01 | 10.10.10.3 | *(private)* | 2026-12-03 | |
| DC01 | 10.10.10.10 | *(private)* | 2026-12-04 | |
| DC02 | 10.10.10.11 | *(private)* | 2026-12-06 | |
| FS01 | 10.10.10.20 | *(private)* | | |
| CL01 | {DHCP lease} | *(private)* | | |
| CL02 | {DHCP lease} | *(private)* | | |
| SIEM01 | {SIEM01_IP} | *(private)* | | |

### 4.3 Firewall rules

The **host firewall on each server is the control** that keeps internet traffic out. Vultr firewall groups are also attached, but the design does not depend on them for the Windows servers.

**Layer 1: Vultr firewall groups** filter traffic arriving on each instance's **public** interface.

| Group | Inbound rules | Applied to |
|---|---|---|
| `fw-gateway` | UDP 51820 from any source (WireGuard silently drops unauthenticated packets). The temporary rule allowing TCP 22 from the administrator's home IP/32 was **removed** once the VPN was working. | GW01 |
| `fw-private` | No inbound rules | DC01 and every later instance |

**Layer 2: host firewalls** control traffic on each server itself, including traffic inside the VPC.

| Host | Firewall | Inbound rules |
|---|---|---|
| GW01 | ufw (default deny incoming, deny routed) | Allow `51820/udp`; allow all in on `wg0`; route `wg0` → `enp8s0` (VPN traffic into the VPC) |
| Windows servers | Windows Firewall (managed by GPO from Phase 6) | **RDP (3389) and ping only from `10.10.10.0/24`**, set by `Initialize-AcmeServer.ps1` |
| Windows servers, `Public` adapter | Windows Firewall block rules | **All new inbound TCP, UDP (except 68 and 546, for DHCP) and ping blocked**. Block rules override allow rules. |
| DC02 | Remote Event Log Management rules | Enabled for `10.10.10.0/24` only, so DC01 can run diagnostics against it |

Since VPN traffic is NATed to GW01's VPC address (10.10.10.3), administrators can reach RDP over the VPN while the internet cannot.

After setup, SSH to GW01 goes through the tunnel only (`ssh root@10.99.0.1`).

### 4.4 Exposure verification

External tests are run from the administrator's laptop with the **VPN disconnected**.

| Date | Test | Expected | Result |
|---|---|---|---|
| 2026-12-04 | `Test-NetConnection <DC01 public IP> -Port 3389` (first run) | Fail | **Failed the check.** RDP was reachable and DC01 answered ping. See 8.1. |
| 2026-12-04 | `Test-NetConnection <DC01 public IP> -Port 3389` (after fix) | Fail | ✔ TCP and ping fail |
| 2026-12-04 | `Test-NetConnection <GW01 public IP> -Port 22` | Fail | ✔ TCP and ping fail |
| 2026-12-06 | TCP 53, 88, 135, 389, 445, 636, 3268, 3389 on DC01's public IP (after promotion) | Fail | **Failed the check.** 88, 389, 636 and 3268 were reachable. See 8.1. |
| 2026-12-06 | Same ports on DC01 after adding the `Public` block rules | Fail | ✔ All fail |
| 2026-12-06 | `Test-NetConnection <DC02 public IP> -Port 3389` (before promotion, first run) | Fail | **Failed the check.** RDP was blocked but DC02 answered ping. See 8.1. |
| 2026-12-06 | Same test on DC02 after the fix, and the port list before promotion | Fail | ✔ All fail |
| 2026-12-07 | Same ports on DC02's public IP, after promotion | Fail | ✔ All fail |

Phase 1 retest:

![External exposure test after the fix (public IPs blurred)](screenshots/phase01-external-exposure-test.png)

### 4.5 VPN configuration

| Setting | Laptop | GW01 (`/etc/wireguard/wg0.conf`) |
|---|---|---|
| Tunnel address | 10.99.0.2/32 | 10.99.0.1/24 |
| Listen port | random | UDP 51820 |
| Peer allowed IPs | `10.10.10.0/24, 10.99.0.0/24` | `10.99.0.2/32` |
| Other | `PersistentKeepalive = 25` | NAT `10.99.0.0/24` out `enp8s0` (masquerade); IP forwarding on |

- **Split tunnel:** only lab traffic goes through the tunnel. Both the VPC range **and** the tunnel range are needed: without `10.99.0.0/24`, the laptop has no route to GW01's tunnel address (found in Phase 1).
- **GW01 interfaces:** `enp1s0` = public, `enp8s0` = VPC, `wg0` = tunnel.
- **DNS over the tunnel:** 10.10.10.10, 10.10.10.11.
- **Key handling:** Private keys never leave the device that generated them. GW01's public key comes from the `PrivateKey` line in `wg0.conf`. After any change to that line, run `wg show wg0 public-key` and update the laptop's peer key to match. Key-free config templates: `infra/gw01-wg0.conf.example`, `infra/laptop.conf.example`.

### 4.6 Windows server baseline

Every Windows server runs `infra/Initialize-AcmeServer.ps1` after its adapters are renamed `VPC` and `Public`. The script does the following:

| Setting | Why |
|---|---|
| VPC adapter MTU 1450 | Vultr's recommended MTU for VPC networks |
| VPC adapter metric 5, public adapter metric 50 | The server's own name resolves to the VPC address first (D26) |
| Public adapter: no DNS registration | Prevents the "multi-homed DC" problem: clients must only ever find DCs on their VPC address |
| Public adapter: file and printer sharing (SMB server) unbound, NetBIOS off | The public adapter is for outbound traffic only |
| DNS servers set to the DCs on both adapters (`-DnsServers`) | Stops domain lookups leaking to Vultr's resolver; skipped on DC01 before promotion |
| RDP and ping restricted to `10.10.10.0/24` | Host-firewall layer of defense in depth (see 4.3) |
| `Public` adapter: block new inbound TCP, UDP (except 68, 546) and ping | AD roles add allow rules for any source; these block rules override them (D25) |
| Rename computer and restart | Consistent hostnames |

Applied to: DC01 (2026-12-04), DC02 (2026-12-06). The `Public` block rules and adapter metrics were added to both afterwards.

### 4.7 Active Directory, DNS and DHCP (Phase 2)

*This section records DC01 as built in Phase 2. Phase 3 changes, including both DCs as DNS servers, are in 4.8.*

**Forest:** `corp.acme.internal` (NetBIOS `ACME`), created on DC01, which holds all five FSMO roles. The AD Recycle Bin is enabled.

#### DNS on a multi-homed domain controller

DC01 has a public and a VPC adapter. Left at defaults, AD can publish both addresses in DNS, and clients that pick the public one are blocked by the firewall, causing slow sign-ins and failed domain joins.

| Measure | Purpose |
|---|---|
| DNS Server listens only on `10.10.10.10` | DNS is answered on the VPC only |
| Both adapters use `10.10.10.10` for DNS | DC01 resolves through itself |
| Public adapter: no DNS registration (4.6) | Keeps the public address out of the zone |
| Netlogon `DnsAvoidRegisterRecords` = `LdapIpAddress`, `GcIpAddress` | Stops Netlogon registering the domain-wide A records for every address |
| Domain and global catalog A records added with the VPC address | Replaces the records Netlogon no longer creates |

The domain and global catalog names resolve only to the VPC address:

![Domain and global catalog names resolving to 10.10.10.10](screenshots/phase02-dns-name-check.png)

**Other DNS settings:** forwarders `1.1.1.1` and `9.9.9.9`; AD-integrated reverse lookup zone for `10.10.10.0/24`.

The domain controller SRV record points to DC01, and external names resolve through the forwarders:

![SRV record and external name resolution](screenshots/phase02-verify-dns.png)

#### DHCP

| Setting | Value |
|---|---|
| Authorized in AD | `dc01.corp.acme.internal` (10.10.10.10) |
| Bound to | VPC adapter only |
| Scope | `ACME-VPC`, 10.10.10.100 – 10.10.10.200, /24, 8-day lease |
| Options | DNS server `10.10.10.10`, domain `corp.acme.internal`, **no router** |
| Dynamic DNS updates | Always; records deleted when the lease expires |
| DNS update account | `ACME\svc-dhcpdns`, an ordinary domain user |

![DHCP scope and FSMO role holders](screenshots/phase02-verify-dhcp-fsmo.png)

![DHCP DNS update credential](screenshots/phase02-dhcp-dns-credential.png)

#### Time

DC01 (PDC Emulator) is configured to sync from `time.windows.com` and `pool.ntp.org`. Verified: DC01 syncs from `pool.ntp.org` at stratum 2.

![DC01 syncing from an external NTP source](screenshots/phase02-external-ntp.png)

### 4.8 Second domain controller and redundancy (Phase 3)

**DC02** runs Windows Server 2025 Core as an additional domain controller, Global Catalog and DNS server.

| Item | Configuration |
|---|---|
| AD site | `VULTR-CANADA`, with subnet `10.10.10.0/24` |
| DNS client order | Each DC uses its partner first, then itself |
| DNS forwarders | `1.1.1.1`, `9.9.9.9` on both (forwarders are per server) |
| DHCP failover | `DC01-DC02`, load balance 50/50, shared secret held in the password manager |
| DHCP DNS update account | `ACME\svc-dhcpdns`, set on each server (failover does not copy it) |
| DHCP options | DNS servers `10.10.10.10` and `10.10.10.11`, domain `corp.acme.internal`, no router |
| Remote management | Server Manager and PowerShell remoting from DC01 |

**Replication** was verified with `repadmin` (0 failures) and by creating a test user on DC01 and reading it from DC02.

![Replication summary with no failures](screenshots/phase03-repl-summary.png)

Both domain controllers are in the `VULTR-CANADA` site, which holds the lab subnet:

![AD Sites and Services showing the site, subnet and both DCs](screenshots/phase03-ad-sites.png)

DC02 is managed without a desktop. Its Server Core menu shows the domain membership and remote management settings:

![sconfig menu on DC02](screenshots/phase03-dc02-sconfig.png)

**DNS check:** the multi-homed DC measures in 4.7 are also applied to DC02, using `10.10.10.11`. A scan of both DNS zones found no A records outside `10.10.10.x`.

**DHCP failover** is in the `Normal` state, and the partners communicate over the VPC on TCP 647:

![DHCP failover in the Normal state](screenshots/phase03-dhcp-failover.png)

![Established failover connection on DC02 over the VPC](screenshots/phase03-dhcp-failover-connection.png)

---

## 5. Conventions

| Item | Value |
|---|---|
| Domain (FQDN) | `corp.acme.internal` |
| NetBIOS name | `ACME` |
| Base DN | `DC=corp,DC=acme,DC=internal` |
| Windows network adapters | Renamed to `VPC` and `Public` on every server |
| Admin account naming | Tier prefix + name, e.g. `t0-{initials/surname}`, `t1-{initials/surname}`, `t2-{initials/surname}` |
| Service account naming | `svc-<purpose>`, e.g. `svc-dhcpdns` |
| GPO names | `ACME-C-<scope>-<purpose>` (computer settings), `ACME-U-<scope>-<purpose>` (user settings) |
| Group prefixes | `GG-` = Global group (a role or set of people) · `DL-` = Domain Local group (a resource permission) |
| DNS forwarders | 1.1.1.1, 9.9.9.9 |
| Time source | DC01 (PDC Emulator) syncs from `time.windows.com` and `pool.ntp.org` |
| AD site | `VULTR-CANADA` |
| DNS client order on DCs | Partner DC first, itself second |
| Screenshot names | `phaseNN-short-description.png` |
| Diagrams | draw.io sources in `docs/diagrams/`, exported PNGs in `docs/screenshots/` |

---

## 6. Cost plan

Vultr bills hourly up to a monthly cap. **Stopped instances are still billed.** Only destroying an instance stops the charges. Windows instances carry a per-vCPU license fee on top of the compute price.

### 6.1 Estimated monthly cost

| Instance | Plan | Compute ≈ | Windows license ≈ | Total ≈ / month |
|---|---|---|---|---|
| GW01 | 1 vCPU / 1 GB | $5 | n/a | $5 |
| DC01 | 2 vCPU / 4 GB | $20 | $32 | $52 |
| DC02 | 1 vCPU / 2 GB | $10 | $16 | $26 |
| FS01 | 1 vCPU / 2 GB | $10 | $16 | $26 |
| CL01 | 1 vCPU / 2 GB | $10 | $16 | $26 |
| CL02 *(optional)* | 1 vCPU / 2 GB | $10 | $16 | $26 |
| SIEM01 *(Phases 9–12)* | 4 vCPU / 8 GB | $40 | n/a | $40 |
| Block Storage + snapshots | small volumes, a few snapshots | | | ~$5–10 |
| **Core lab** (GW01, DC01, DC02, FS01, CL01, CL02) | | | | **≈ $160 / month** |
| **Everything running** (core + SIEM01) | | | | **≈ $200 / month** |

Estimates, verified against the Vultr deploy page before each deployment. **Projected project total:** about $250 on a 6-week schedule.

**Actual deploy-page prices (Phase 1):**

| Instance | Instance cost | Features | Total at deploy | Total now (backups off) |
|---|---|---|---|---|
| GW01 | $5.00/mo | Automatic Backups $1.00/mo | $6.00/mo | **$5.00/mo** |
| DC01 | $20.00/mo | Automatic Backups $4.00/mo + Windows license $32.00/mo | $56.00/mo | **$52.00/mo** |

Automatic Backups added about 20% to each instance's price. They were **disabled on 2026-12-04**, which saves $5/month on the current instances and about $20/month across the full lab (D19).

**Actual spend to date:** $5.92 (2026-12-07, end of Phase 3).

### 6.2 Budget and credit

| Item | Value |
|---|---|
| Target budget | ${amount} |
| Promotional credit | ${amount}, expires {date} |
| Target completion date | {date} |

### 6.3 Cost controls

1. Deploy instances only in the phase that needs them; SIEM01 is created in Phase 9.
2. Destroy (not stop) instances that are no longer needed; snapshot first if they may be needed again.
3. Check Vultr Billing weekly and log actual spend.
4. Delete old snapshots and unattached Block Storage volumes.
5. Domain controllers are never restored from snapshots taken at different times, to avoid USN rollback.
   The DC01 snapshot from the end of Phase 2 predates DC02, so it must not be restored while DC02 is part of the domain.
6. Tear down the whole environment at project completion and confirm no further charges the next day.

---

## 7. Decisions

Each significant design choice, the alternatives considered, and the reasoning.

| # | Decision | Alternatives considered | Rationale |
|---|---|---|---|
| D1 | Host the lab on **Vultr** cloud | Local Hyper-V / VirtualBox | Adds cloud networking and security skills (VPC, firewall groups, VPN); the environment runs without depending on local hardware. |
| D2 | Admin access only through a **WireGuard VPN gateway** | Opening RDP (3389) to the internet; RDP restricted to home IP | Zero public exposure for Windows servers. Public RDP is one of the most attacked services on the internet. WireGuard exposes one UDP port that ignores unauthenticated packets, so the gateway can't even be detected by a scan. |
| D3 | **Split-tunnel** VPN (`10.10.10.0/24` and `10.99.0.0/24`) | Full tunnel (all laptop traffic) | Only lab traffic needs the tunnel; general browsing stays on the normal connection and adds no load to GW01. |
| D4 | **NAT (masquerade)** on GW01 | Adding static routes to every Windows server | The servers need no route changes. The VPC configuration stays simple. |
| D5 | Use a **custom VPC range** of `10.10.10.0/24` | Vultr's auto-assigned range | Predictable, easy-to-remember addressing for static server IPs and DHCP scope. |
| D6 | **Windows Server instances as workstations** | Windows 10/11 clients | Vultr only permits its own licensed Windows Server images; custom ISOs and desktop Windows aren't available. |
| D7 | **DC02 runs Server Core** | Second full Desktop Experience DC | Smaller attack surface, lower resource use, and practice with command-line administration. |
| D8 | **DHCP failover** across DC01 and DC02 | Single DHCP server | The VPC has no DHCP of its own, so DHCP is critical. Failover removes a single point of failure. |
| D9 | Domain name **`corp.acme.internal`** | `.local`, or a public domain | `.internal` is reserved by ICANN (2024) for private use and will never be a public TLD; `.local` conflicts with mDNS/Bonjour. |
| D10 | Use **1 vCPU for every Windows server except DC01** | 2 vCPU everywhere | The Windows license is billed per vCPU, and these roles run fine on 1 vCPU. DC01 gets 2 vCPU because it holds every core role. |
| D11 | **Ed25519 SSH key** authentication for Linux hosts | Password authentication; RSA keys | Keys can't be guessed by brute force; Ed25519 keys are short, fast, and current best practice. |
| D12 | Region: **Toronto (CA)** | Other North American regions | Closest region with Block Storage, for lower Remote Desktop latency. |
| D13 | {CL02 included / skipped} | {the other option} | {e.g. "Separates standard-user and IT-admin workstations for realistic tiering" or "Saves ~$26/month; CL01 handles IT tasks"} |
| D14 | **Restrict RDP and ping at the Windows Firewall** to `10.10.10.0/24` | Rely on the cloud firewall alone | Phase 1 testing showed DC01 reachable from the internet (see 8.1). The server has to protect itself. Built into `Initialize-AcmeServer.ps1` so every server gets it. |
| D15 | Keep **ufw enabled** on GW01 and add explicit rules | Disable ufw and rely on `fw-gateway` | Same defense-in-depth reasoning as D14. Vultr's Ubuntu image ships with ufw on (SSH only), so the WireGuard, tunnel and forwarding rules are added explicitly. |
| D16 | Keep the **self-chosen static IPs** (`.10`, `.11`, `.20`) | Switch to Vultr-assigned VPC IPs | Testing showed the VPC doesn't enforce assigned IPs, so the predictable scheme works. |
| D17 | **Remove the SSH rule** from `fw-gateway` once the VPN works | Keep SSH open to the home IP | SSH is only reachable through the tunnel, so GW01 exposes nothing but UDP 51820. The Vultr web console is the fallback if the tunnel breaks. |
| D18 | Keep a **separate "current state" network diagram** per milestone | Only the final target diagram | Shows what actually exists at each stage, including verified blocked paths, and makes progress easy to follow. |
| D19 | **Disable Vultr Automatic Backups**; use manual snapshots at milestones | Keep Automatic Backups on every instance | This is a short-lived test lab, not production. Backups added ~20% to each instance's cost. Manual snapshots at the end of Phases 2, 5 and 7 give enough recovery points, and AD-aware recovery is tested separately in Phase 11. In production, scheduled backups would stay on. |
| D20 | **DNS answers and registers on the VPC only** on domain controllers | Leave the multi-homed defaults | Clients must only ever be given the DC's VPC address; the public one is firewalled (4.7, 4.8). |
| D21 | **DHCP bound to the VPC adapter, with no router option** | Default bindings; hand out a gateway | DHCP must never serve Vultr's public network, and each server already has its default gateway on the public adapter. |
| D22 | **Separate low-privilege account for DHCP dynamic DNS updates** | Let DHCP register records as the domain controller | On a DC, DHCP would otherwise create records with the DC's own highly privileged identity. |
| D23 | **Named Tier 0 admin account**; built-in Administrator is break-glass only | Keep using Administrator | Actions can be traced to a person, and the built-in account stays out of daily use. |
| D24 | **Enable the AD Recycle Bin at forest creation** | Enable it later | It can't recover objects deleted before it was turned on. Enabling it is irreversible. |
| D25 | **Block all new inbound traffic on the `Public` adapter** of Windows servers | Scope each allow rule to the VPC | Promotion and new roles add rules open to any source. One set of block rules covers present and future ones. |
| D26 | **Prefer the VPC adapter** by interface metric on multi-homed servers | Leave automatic metrics | Services that look up the server's own name should get the VPC address first. |
| D27 | **Admin and exception groups live in `Admin\Groups`**, outside the OUs identity admins can change | Keep every group together under `Groups` | Identity admins can change membership in `Groups\Roles`. If the privileged groups (`GG-Tier1-ServerAdmins` and the like) lived there, a help desk account could add itself to one. Verified: `t2-mpaul` gets "Insufficient access rights" adding itself to `GG-Tier1-ServerAdmins`. |
| D28 | **Delegate to `GG-Role-HelpDesk` and `GG-Role-IdentityAdmins` on specific OUs only** (`ACME\Users`, `ACME\Disabled\Users`, `ACME\Groups\Roles`), never on `ACME` or the domain root | Delegating higher up for simplicity | Rights inherit downward, so a higher grant reaches the `Admin` OU. Scoped delegation keeps admin accounts out of help desk reach; resetting `t0-mpaul` as `t2-mpaul` is denied. Help desk rights are scripted in `Set-AcmeDelegation.ps1`. Identity admin rights were set with the Delegation of Control wizard: *Create, delete, and manage user accounts* on `ACME\Users` and `ACME\Disabled\Users`, and *Modify the membership of a group* on `ACME\Groups\Roles`. |
| D29 | **Four separate accounts per admin** (user, `t2-`, `t1-`, `t0-`), with `t0-` in **Protected Users** and marked not delegatable | One admin account for everything | A compromised workstation should never expose a credential that controls servers or the domain. Protected Users blocks NTLM and credential caching, so Tier 0 sign-in uses Kerberos and DCs are reached by name. The built-in `Administrator` stays outside Protected Users as the break-glass account. |
| D30 | **Build OUs and groups with idempotent scripts** (`Build-AcmeOUs.ps1`, `Build-AcmeGroups.ps1`) | Create them by hand in ADUC | Repeatable and reviewable: a second run changes nothing (22 OUs, 27 groups, 18 nestings), and the whole structure can be rebuilt after teardown. |
| D{n} | {Add new decisions as the build progresses} | | |

---

## 8. Security notes

- Vultr account protected with two-factor authentication.
- No secrets are committed to this repository: WireGuard private keys, SSH private keys, Windows Administrator/DSRM passwords and service secrets are stored in {password manager name}.
- `.gitignore` excludes `*.key`, `wg*.conf`, `.env`, `*.tfstate*`, logs and handoff files. WireGuard configs are committed only as redacted `*.example` templates.
- All sample data in `data/` is fictional.
- Public IPs, account names and resource IDs are removed or blurred in documentation and screenshots before publication.

### 8.1 Findings and fixes

| Date | Finding | Cause | Fix |
|---|---|---|---|
| 2026-12-03 | SSH private key saved with a `.pub` name, so it looked like the public key | Wrong file name typed at the `ssh-keygen` prompt | Key deleted and regenerated at the default path (`~/.ssh/id_ed25519`) |
| 2026-12-04 | GW01's WireGuard private key visible in a troubleshooting screenshot | Ran `cat` on the key file during debugging | Keys regenerated; screenshot not kept; private keys are never displayed now |
| 2026-12-04 | DC01 RDP (3389) and ping reachable from the internet | Vultr's Windows image allows RDP from anywhere | Windows Firewall RDP and ping scoped to `10.10.10.0/24`; external retest passes (4.4) |
| 2026-12-06 | `Resolve-DnsName` for DC01, run on DC01, listed its public IP | Appears to be the server answering locally about its own name (`Section: Question`) | No change needed: the DNS zone and a query to `10.10.10.10` returned only the VPC address |
| 2026-12-06 | Unbinding DHCP from the public adapter failed (Win32 error 87) | Likely because the adapter is DHCP-addressed, so there was no binding to remove | No change needed: `Get-DhcpServerv4Binding` listed only `VPC` |
| 2026-12-06 | DHCP warned that no DNS update credentials were configured (event 1056) | Default configuration on a domain controller | Added `svc-dhcpdns` as the update credential (D22) |
| 2026-12-06 | `dcdiag` reported DHCP errors and failed the DFSREvent and SystemLog tests | Events logged during setup | DHCP authorization, its groups, SYSVOL/NETLOGON shares and later success events checked. Re-run shows only DFSREvent, which counts the last 24 hours of events (8.2) |
| 2026-12-06 | DC01 Kerberos, LDAP, LDAPS and Global Catalog ports reachable from the internet after promotion | Promotion added allow rules for any source | Block rules on the `Public` adapter (D25), added to `Initialize-AcmeServer.ps1`; external retest passes (4.4) |
| 2026-12-06 | DC02 answered ping on its public IP | A second firewall rule allowed ping from any source | Rule limited, then `Public` adapter block rules applied (D25); retest passes (4.4) |
| 2026-12-07 | DC02's public IP registered in DNS | Multi-homed DC fix not fully applied to DC02 | Fix applied (4.7); both DNS servers return only the VPC address |
| 2026-12-07 | DHCP failover `CommunicationInterrupted`; DC02 listening on its public IP | Likely an address saved when the relationship was created, while the public address was preferred | Adapter metrics set (D26), relationship removed and recreated; state `Normal` |
| 2026-12-07 | `dcdiag` could not read DC02's event logs remotely | Remote Event Log Management firewall rules not enabled | Rules enabled, limited to `10.10.10.0/24` |
| 2026-12-04 | DC01 RDP (3389) and ping reachable from the internet with `fw-private` attached | The cloud firewall was not being applied to DC01, and Vultr's Windows image allows RDP from anywhere | Windows Firewall RDP and ping scoped to `10.10.10.0/24`; `fw-private` re-applied; external retest passes (4.4) |
| 2026-12-08 | Identity admins' delegated rights were inherited into the `Admin` OU (seen as `<Inherited from parent>` in `dsacls`) | The Delegation of Control wizard was run on a higher-level container instead of `ACME\Users` | Entries removed with `dsacls <DN> /R`, wizard re-run on the three intended OUs; `dsacls` now shows no `IdentityAdmins` entries on `Admin` or `ACME` (D28) |

### 8.2 Open items

| Item | Due |
|---|---|
| Re-run `dcdiag /q` on both DCs and confirm the DFSREvent failure (setup events, 24-hour window) has cleared | After 2026-12-08 |

---

## 9. Change log

| Date | Change |
|---|---|
| 2026-12-03 | Initial design document (Phase 0) |
| 2026-12-04 | Phase 1 complete. Added: <br>• current-state network diagram, instance status, GW01 VPC IP <br>• VPC IP finding, IP record <br>• two-layer firewall design and exposure verification <br>• detailed VPN configuration and the Windows server baseline <br>• actual deploy prices <br>• decisions D12 and D14–D19 <br>• security findings and open items |
| 2026-12-04 | Disabled Vultr Automatic Backups on GW01 and DC01 (D19); updated the cost table |
| 2026-12-06 | Phase 2 build. Added: <br>• AD, DNS and DHCP configuration (4.7) with screenshots <br>• service account naming <br>• decisions D20–D24 <br>• Phase 2 findings and open items <br>• end-of-phase DC01 snapshot taken (D19) |
| 2026-12-06 | Closed AD ports exposed on DC01. Added `Public` adapter block rules (4.3, 4.6, D25), test results and open items |
| 2026-12-07 | Phase 3 build. Added DC02, replication, site and DHCP failover (4.8), adapter metrics (D26), test results and findings |
| 2026-12-07 | Review after Phase 3: DC02 evidence and screenshots, exposure results, conventions, spend and snapshot warning |
| 2026-12-08 | Phase 4 complete. Added decisions D27–D30 (admin group placement, scoped delegation, tiered accounts with Protected Users, scripted OU and group build) and the inherited-delegation finding in 8.1 |
