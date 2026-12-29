# Acme Corp Identity Lab: Design Document

| | |
|---|---|
| **Author** | Kai Adams |
| **Created** | 2026-12-03 |
| **Last updated** | 2026-12-29 |
| **Status** | Complete (Phases 0-9). See the [demo video](https://youtu.be/oqMefs6GAgI). All Vultr resources are destroyed; final spend: $126.64. |

## 1. Purpose

This is the design reference for the Acme Corp Identity Lab, an enterprise Active Directory environment hosted on Vultr. The lab covers identity and access, Group Policy hardening, automated onboarding and offboarding, and help desk operations. Here you'll find the network and instance layout, naming conventions, cost plan and the reason for each design decision. It is updated as the lab is built.

**Design principle:** No Windows server accepts connections from the internet. All administrative access goes through a single WireGuard VPN gateway.

---

## 2. Architecture

![Network diagram](screenshots/phase05-network-diagram.png)

Editable source: [`diagrams/phase05-network-diagram.drawio`](diagrams/phase05-network-diagram.drawio). Drawn at the end of Phase 5; no hosts have been added since.

**Access path:** Admin laptop → WireGuard tunnel → GW01 → NAT onto the VPC → internal servers. GW01 masquerades tunnel traffic onto the VPC, so the Windows servers see it coming from GW01's VPC address and need no extra routes.

**Changes since Phase 1:**
- **DC01** is now a domain controller running DNS and DHCP (4.7).
- **DC02** was added at `10.10.10.11` as a second domain controller with DHCP failover (4.8).
- **FS01** was added at `10.10.10.20` with a Block Storage data volume (4.9).
- **CL01 and CL02** take their addresses from the lab's DHCP scope (4.9).

All hosts are reached over the same VPN path.

---

## 3. Instances

| Host | Role | Vultr image | Plan (vCPU / RAM) | VPC IP | Runs during | Status |
|---|---|---|---|---|---|---|
| GW01 | WireGuard VPN gateway | Ubuntu 24.04 LTS | 1 / 1 GB | 10.10.10.3 (Vultr-assigned) | Phases 1–9 | Destroyed; ran from 2026-12-03 |
| DC01 | DC, Global Catalog, DNS, DHCP, all FSMO roles, NTP source | Windows Server 2025 Standard | 2 / 4 GB | 10.10.10.10 (static) | Phases 1–9 | Destroyed; ran from 2026-12-04; promoted to domain controller 2026-12-06 |
| DC02 | DC, Global Catalog, DNS, DHCP failover | Windows Server 2025 Core | 1 / 2 GB | 10.10.10.11 (static) | Phases 3–9 | Destroyed; ran from 2026-12-06; promoted to domain controller 2026-12-07 |
| FS01 | File server, FSRM | Windows Server 2025 Standard | 1 / 2 GB + 40 GB Block Storage | 10.10.10.20 (static) | Phases 5–9 | Destroyed; ran from 2026-12-09; joined to the domain, in `Computers\Servers` |
| CL01 | Standard user workstation | Windows Server 2025 Standard | 1 / 2 GB | DHCP (.100–.200) | Phases 5–9 | Destroyed; ran from 2026-12-10; joined to the domain, in `Computers\Workstations` |
| CL02 | IT / help desk workstation + RSAT | Windows Server 2025 Standard | 1 / 2 GB | DHCP (.100–.200) | Phases 5–9 | Destroyed; ran from 2026-12-10; joined to the domain, in `Computers\Workstations` |

All instances use Vultr **Cloud Compute, Shared CPU, Regular Performance** plans in the **Toronto** region, which offers Block Storage. Vultr Automatic Backups are **disabled** on all instances (see D19); recovery relies on manual snapshots at milestones. CL02 is included as the IT workstation (D13).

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

**Finding (Phase 1):** The VPC does not enforce Vultr-assigned IPs. DC01 was given the self-chosen address `10.10.10.10` instead of its Vultr-assigned one, and it is reachable at that address over the VPN. So the plan's static addresses (`.10`, `.11`, `.20`) stay.

### 4.2 IP record

Public IPs are **not recorded in this repository**. They are kept in the private lab journal and are blurred in every published screenshot.

| Host | VPC IP | Public IP | Deployed | Destroyed |
|---|---|---|---|---|
| GW01 | 10.10.10.3 | *(private)* | 2026-12-03 | |
| DC01 | 10.10.10.10 | *(private)* | 2026-12-04 | |
| DC02 | 10.10.10.11 | *(private)* | 2026-12-06 | |
| FS01 | 10.10.10.20 | *(private)* | 2026-12-09 | |
| CL01 | 10.10.10.150 (DHCP lease) | *(private)* | 2026-12-10 | |
| CL02 | 10.10.10.100 (DHCP lease) | *(private)* | 2026-12-10 | |

### 4.3 Firewall rules

The host firewall on each server is what keeps internet traffic out. Vultr firewall groups are attached too, but the Windows servers don't depend on them.

**Layer 1: Vultr firewall groups** filter traffic arriving on each instance's **public** interface.

| Group | Inbound rules | Applied to |
|---|---|---|
| `fw-gateway` | UDP 51820 from any source (WireGuard silently drops unauthenticated packets). The temporary rule allowing TCP 22 from the administrator's home IP/32 was **removed** once the VPN was working. | GW01 |
| `fw-private` | No inbound rules | DC01 and every later instance |

**Layer 2: host firewalls** control traffic on each server itself, including traffic inside the VPC.

| Host | Firewall | Inbound rules |
|---|---|---|
| GW01 | ufw (default deny incoming, deny routed) | Allow `51820/udp`; allow all in on `wg0`; route `wg0` → `enp8s0` (VPN traffic into the VPC) |
| Windows servers | Windows Firewall. `ACME-C-All-SecurityBaseline` keeps it on for member servers and workstations, not domain controllers; the rules are not set by GPO | RDP (3389) and ping only from `10.10.10.0/24`, set by `Initialize-AcmeServer.ps1` |
| Windows servers, `Public` adapter | Windows Firewall block rules | All new inbound TCP, UDP (except 68 and 546, for DHCP) and ping blocked. Block rules override allow rules. |
| DC02 | Remote Event Log Management rules | Enabled for `10.10.10.0/24` only, so DC01 can run diagnostics against it |

VPN traffic is NATed to GW01's VPC address (10.10.10.3), so administrators can reach RDP over the VPN and the internet can't.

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
| 2026-12-09 | `Test-NetConnection <FS01 public IP> -Port 3389` | Fail | ✔ TCP and ping fail |

Phase 1 retest:

![External exposure test after the fix (public IPs blurred)](screenshots/phase01-external-exposure-test.png)

### 4.5 VPN configuration

| Setting | Laptop | GW01 (`/etc/wireguard/wg0.conf`) |
|---|---|---|
| Tunnel address | 10.99.0.2/32 | 10.99.0.1/24 |
| Listen port | random | UDP 51820 |
| Peer allowed IPs | `10.10.10.0/24, 10.99.0.0/24` | `10.99.0.2/32` |
| Other | `PersistentKeepalive = 25` | NAT `10.99.0.0/24` out `enp8s0` (masquerade); IP forwarding on |

- **Split tunnel:** only lab traffic goes through the tunnel. Both the VPC range and the tunnel range are needed: without `10.99.0.0/24`, the laptop has no route to GW01's tunnel address (found in Phase 1).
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

Applied to: DC01 (2026-12-04), DC02 (2026-12-06), FS01 (2026-12-09), CL01 and CL02 (2026-12-10). The `Public` block rules and adapter metrics were added to DC01 and DC02 afterwards; the later servers got them from the start.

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

### 4.9 File services and workstations (Phase 5)

#### FS01 storage and administration

| Item | Configuration |
|---|---|
| Data volume | 40 GB HDD Block Storage volume, attached to FS01, GPT, NTFS, `E:` labelled `Data` (D31) |
| Share root | `E:\Shares` |
| OU | `ACME\Computers\Servers` |
| Domain join account | `t1-mpaul` (Tier 1), D36 |
| Local Administrators | Domain Admins, `GG-Tier1-ServerAdmins` (by `ACME-C-Servers-AdminAccess` since Phase 6), `acme-lapsadmin` and the built-in Administrator |
| Roles | File Server, File Server Resource Manager (FSRM) |

#### NTFS permissions (AGDLP)

Inheritance is removed on every folder, and SYSTEM and BUILTIN\Administrators have Full Control. Users are never granted access directly: users go in global (`GG-`) groups, global groups are nested in domain local (`DL-`) groups, and only DL groups appear in the permissions.

| Folder | NTFS permissions (in addition to SYSTEM / Administrators: Full Control) |
|---|---|
| `Departments` (root) | Authenticated Users: Read & Execute, *this folder only* |
| `Departments\<Dept>` (Engineering, Finance, HR, IT, Sales) | `DL-FS01-<Dept>-RW`: Modify · `DL-FS01-<Dept>-RO`: Read & Execute |
| `Public` | `DL-FS01-Public-RW`: Modify |
| `Home` | `DL-FS01-Home-Manage`: Modify, inherited by every home folder (D33) |
| `ITLogs` | `DL-FS01-ITLogs-RW`: Modify |
| `Reports` | `DL-FS01-Reports-RW`: Modify · `DL-FS01-Reports-RO`: Read & Execute |

The Departments root grants Read & Execute without inheritance, so users can open the share but get no rights on any department folder from it.

![icacls output: only SYSTEM, Administrators and DL groups](screenshots/phase05-fs01-ntfs-check.png)

#### Shares

| Share | Path | Access-based enumeration | Hidden |
|---|---|---|---|
| `Departments` | `E:\Shares\Departments` | On | No |
| `Public` | `E:\Shares\Public` | Off | No |
| `Home$` | `E:\Shares\Home` | On | Yes |
| `ITLogs$` | `E:\Shares\ITLogs` | Off | Yes |
| `Reports$` | `E:\Shares\Reports` | Off | Yes |

Every share grants Administrators Full and Authenticated Users Change, except `Home$`, where `DL-FS01-Home-Manage` also has Full (D47). NTFS decides who can open what (D32). Access-based enumeration (ABE) hides folders a user can't open.

![Shares and ABE settings](screenshots/phase05-fs01-shares-check.png)

#### FSRM

| Path | Setting | Effect |
|---|---|---|
| `E:\Shares\Home` | Auto quota, template `2 GB Limit` | Every new home folder gets a 2 GB hard limit |
| `E:\Shares\Departments` | File screen, template `Block Executable Files` | Executable types (`.exe`, `.bat`, `.ps1` and others) can't be saved |

![FSRM auto quota and file screen](screenshots/phase05-fs01-fsrm-check.png)

#### Workstations

| Item | Configuration |
|---|---|
| Addressing | DHCP from the lab scope: CL01 `10.10.10.150`, CL02 `10.10.10.100`. The VPC passes DHCP, so no static fallback was needed |
| Domain join account | `t2-mpaul` (Tier 2), D36 |
| OU | `ACME\Computers\Workstations`, automatically through `redircmp` |
| Remote Desktop | `ACME\Domain Users` is in Remote Desktop Users on both, added by `ACME-C-Workstations-AdminAccess` since Phase 6 |
| CL02 admin tools | RSAT AD tools, Group Policy Management, DNS and DHCP consoles (D13) |
| Session limit | Two simultaneous RDP sessions per workstation without extra licensing (D6) |

Both workstations received leases from the lab's DHCP server:

![DHCP leases for CL01 and CL02](screenshots/phase05-dc01-dhcp-leases.png)

#### Access verification

Signed in to CL01 as `test.finance` (member of `GG-Dept-Finance`):

| Test | Expected | Result |
|---|---|---|
| Browse `\\FS01\Departments` | Only Finance visible | ✔ Only Finance visible (ABE) |
| Open `\\FS01\Departments\HR` | Access denied | ✔ Access denied |
| Write a `.txt` file to Finance | Allowed | ✔ Allowed |
| Write a `.bat` file to Finance | Blocked | ✔ Blocked by the file screen |

![ABE showing only Finance, and HR denied](screenshots/phase05-cl01-abe-access-denied.png)

#### Baseline security scan

PingCastle 4.1.2.0 was run on CL02 as the normal user `mpaul`, before any hardening (D35). Score: **40 / 100** (lower is better). The overall score is the highest of the four categories.

| Category | Score |
|---|---|
| Stale Objects | 35 |
| Privileged Accounts | 30 |
| Trusts | 0 |
| Anomalies | 40 |

![PingCastle baseline score](screenshots/phase05-pingcastle-baseline.png)

The findings that remain are listed in 8.3. The scan after Phase 6 (4.10) is compared against this one.

### 4.10 Group Policy baseline (Phase 6)

Full per-GPO detail (links, settings, why, how verified) is in [`gpo-baseline.md`](gpo-baseline.md). The Central Store of Group Policy templates is in SYSVOL, so every admin edits GPOs with the same settings.

| GPO | Linked to | Purpose |
|---|---|---|
| Default Domain Policy | Domain root | Password and lockout policy (D37) |
| `PSO-Privileged` (fine-grained policy) | Domain Admins, `GG-Tier1-ServerAdmins`, `GG-Tier2-WorkstationAdmins` | Stricter admin password rules (D38) |
| `ACME-C-All-LAPS` | `ACME\Computers` | Windows LAPS (D39) |
| `ACME-C-Workstations-LAPSDecrypt` / `ACME-C-Servers-LAPSDecrypt` | Workstations / Servers | Per-tier LAPS password decryptor (D40) |
| `ACME-C-Workstations-AdminAccess` / `ACME-C-Servers-AdminAccess` | Workstations / Servers | Local admins and tier sign-in restrictions (D42) |
| `ACME-C-Workstations-DataProtection` | Workstations | Block RDP drive and clipboard redirection (D43) |
| `ACME-U-Users-DriveMaps` | `ACME\Users` | `P:` Public and department `S:` drives (D44) |
| `ACME-U-Users-USBBlock` | `ACME\Users` | Block removable storage (D43) |
| `ACME-C-All-SecurityBaseline` | `ACME\Computers` | NLA, LLMNR off, NTLMv2 only, idle lock, banner, firewall (D45) |

#### Windows LAPS
- Schema extended with `Update-LapsADSchema`, run with Schema Admins membership that was removed straight afterwards (D41).
- Each machine's `acme-lapsadmin` account gets a 20-character password, rotated every 30 days and stored encrypted in AD.
- Read access: Workstations to `GG-Tier2-WorkstationAdmins`, Servers to `GG-Tier1-ServerAdmins`. Decryption is limited to the same group by the decryptor GPOs.
- Verified: Tier 2 reads the CL01 and CL02 passwords, Tier 1 reads FS01's, a normal user gets nothing, and Domain Admins can no longer decrypt either tier's passwords.

![Tier 2 reads workstation LAPS passwords (passwords blurred)](screenshots/phase06-cl02-laps-read-t2.png)

#### Tier sign-in restrictions
In this lab every sign-in is an RDP sign-in, so *Deny log on through Remote Desktop Services* and *Deny log on locally* are the main tiering control. Workstations deny Tier 0 and Tier 1 groups; servers deny Tier 0 and Tier 2 groups. Network logons across tiers are not denied (a next step).

![t0-mpaul refused on CL01](screenshots/phase06-cl01-t0-logon-denied.png)

#### Data-leak controls and exceptions
Drive and clipboard redirection are blocked on workstations; CL02 (IT) is exempt through `GG-Exception-ITWorkstations`, which is denied *Apply group policy* on that GPO. The group must contain `CL02$` and CL02 must have restarted since it was added.

![CL02 filtered out of DataProtection](screenshots/phase06-cl02-gpresult-filtered.png)

#### Post-GPO security scan

PingCastle 4.1.2.0 again, on CL02 as `mpaul`, after the Phase 6 GPOs: **30 / 100**, down from 40.

| Category | Baseline | After Phase 6 |
|---|---|---|
| Stale Objects | 35 | 20 |
| Privileged Accounts | 30 | 30 |
| Trusts | 0 | 0 |
| Anomalies | 40 | 20 |

Fixed: A-LAPS-Not-Installed (15), A-MinPwdLen (10), S-OldNtlm (15), A-NoGPOLLMNR (0). New: A-LAPS-Joined-Computers (5). The remaining findings are in 8.3.

![PingCastle after Phase 6](screenshots/phase06-pingcastle-post-gpo.png)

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
| LAPS-managed local admin | `acme-lapsadmin` on every domain member; the built-in Administrator is left alone (D39) |
| GPO exception groups | `GG-Exception-<purpose>`, denied *Apply group policy* on the GPO they exempt (D43) |
| Group prefixes | `GG-` = Global group (a role or set of people) · `DL-` = Domain Local group (a resource permission) |
| File permission groups | `DL-<server>-<folder>-<RW / RO / Manage>`, e.g. `DL-FS01-Finance-RW` |
| Hidden shares | Name ends in `$` (`Home$`, `ITLogs$`, `Reports$`) |
| Computer OUs | Servers in `ACME\Computers\Servers`; workstations in `ACME\Computers\Workstations` (the `redircmp` default) |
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
| CL02 | 1 vCPU / 2 GB | $10 | $16 | $26 |
| Block Storage + snapshots | small volumes, a few snapshots | | | ~$5–10 |
| **Core lab** (GW01, DC01, DC02, FS01, CL01, CL02) | | | | **≈ $160 / month** |

These are estimates, checked against the Vultr deploy page before each deployment.

**Actual deploy-page prices (Phase 1):**

| Instance | Instance cost | Features | Total at deploy | Total now (backups off) |
|---|---|---|---|---|
| GW01 | $5.00/mo | Automatic Backups $1.00/mo | $6.00/mo | **$5.00/mo** |
| DC01 | $20.00/mo | Automatic Backups $4.00/mo + Windows license $32.00/mo | $56.00/mo | **$52.00/mo** |
| FS01 | $10.00/mo | Windows license $16.00/mo | $26.00/mo | **$26.00/mo** |
| CL01 + CL02 | $10.00/mo each | Windows license $16.00/mo each | $52.00/mo | **$52.00/mo** |
| Block Storage (FS01 data) | 40 GB HDD | n/a | $1.00/mo | **$1.00/mo** |

Automatic Backups added about 20% to each instance's price. They were **disabled on 2026-12-04**, which saves $5/month on the current instances and about $20/month across the full lab (D19). Instances deployed later never had them on.

**Final spend:** $126.64 (2026-12-29). With all six machines running, the lab cost about $6 a day.

### 6.2 Cost controls

1. Deploy instances only in the phase that needs them.
2. Destroy (not stop) instances that are no longer needed; snapshot first if they may be needed again.
3. Check Vultr Billing weekly and log actual spend.
4. Delete old snapshots and unattached Block Storage volumes.
5. Domain controllers are never restored from snapshots taken at different times, to avoid USN rollback.
   The DC01 snapshot from the end of Phase 2 predates DC02, so it must not be restored while DC02 is part of the domain.
   The end-of-Phase-5 snapshots of DC01, DC02 and FS01 were taken back to back (2026-12-10) and form a consistent set.
6. Tear down the whole environment at project completion and confirm no further charges the next day.

---

## 7. Decisions

The main design choices, what else was considered and why each one won.

| # | Decision | Alternatives considered | Rationale |
|---|---|---|---|
| D1 | Host the lab on **Vultr** cloud | Local Hyper-V / VirtualBox | Adds cloud networking and security skills (VPC, firewall groups, VPN); the environment runs without depending on local hardware. |
| D2 | Admin access only through a **WireGuard VPN gateway** | Opening RDP (3389) to the internet; RDP restricted to home IP | Windows servers have no public exposure. Public RDP is one of the most attacked services on the internet. WireGuard exposes one UDP port that ignores unauthenticated packets, so the gateway can't even be detected by a scan. |
| D3 | **Split-tunnel** VPN (`10.10.10.0/24` and `10.99.0.0/24`) | Full tunnel (all laptop traffic) | Only lab traffic needs the tunnel; general browsing stays on the normal connection and adds no load to GW01. |
| D4 | **NAT (masquerade)** on GW01 | Adding static routes to every Windows server | The servers need no route changes, which keeps the VPC configuration simple. |
| D5 | Use a **custom VPC range** of `10.10.10.0/24` | Vultr's auto-assigned range | Predictable, easy-to-remember addressing for static server IPs and DHCP scope. |
| D6 | **Windows Server instances as workstations** | Windows 10/11 clients | Vultr only permits its own licensed Windows Server images; custom ISOs and desktop Windows aren't available. |
| D7 | **DC02 runs Server Core** | Second full Desktop Experience DC | Smaller attack surface, lower resource use, and practice with command-line administration. |
| D8 | **DHCP failover** across DC01 and DC02 | Single DHCP server | The VPC has no DHCP of its own, so DHCP is critical. Failover removes a single point of failure. |
| D9 | Domain name **`corp.acme.internal`** | `.local`, or a public domain | `.internal` is reserved by ICANN (2024) for private use and will never be a public TLD; `.local` conflicts with mDNS/Bonjour. |
| D10 | Use **1 vCPU for every Windows server except DC01** | 2 vCPU everywhere | The Windows license is billed per vCPU, and these roles run fine on 1 vCPU. DC01 gets 2 vCPU because it holds every core role. |
| D11 | **Ed25519 SSH key** authentication for Linux hosts | Password authentication; RSA keys | Keys can't be guessed by brute force; Ed25519 keys are short, fast, and current best practice. |
| D12 | Region: **Toronto (CA)** | Other North American regions | Closest region with Block Storage, for lower Remote Desktop latency. |
| D13 | **CL02 included** as a separate IT workstation with RSAT | Skip CL02 (saves ~$26/month) and do IT tasks on CL01 | Separates the standard-user workstation from the admin one, as in a real tiered environment. Admin tools are used from CL02 instead of signing in to the domain controllers. |
| D14 | **Restrict RDP and ping at the Windows Firewall** to `10.10.10.0/24` | Rely on the cloud firewall alone | Phase 1 testing showed DC01 reachable from the internet (see 8.1). So each server has to protect itself. The rule is built into `Initialize-AcmeServer.ps1`, which every server runs. |
| D15 | Keep **ufw enabled** on GW01 and add explicit rules | Disable ufw and rely on `fw-gateway` | Same defense-in-depth reasoning as D14. Vultr's Ubuntu image ships with ufw on (SSH only), so the WireGuard, tunnel and forwarding rules are added explicitly. |
| D16 | Keep the **self-chosen static IPs** (`.10`, `.11`, `.20`) | Switch to Vultr-assigned VPC IPs | Testing showed the VPC doesn't enforce assigned IPs, so the predictable scheme works. |
| D17 | **Remove the SSH rule** from `fw-gateway` once the VPN works | Keep SSH open to the home IP | SSH is only reachable through the tunnel, so GW01 exposes nothing but UDP 51820. The Vultr web console is the fallback if the tunnel breaks. |
| D18 | Keep **one network diagram of what is actually running** | A diagram per milestone | It shows only what exists, including the paths verified as blocked, and there is one file to keep current. |
| D19 | **Disable Vultr Automatic Backups**; use manual snapshots at milestones | Keep Automatic Backups on every instance | This is a short-lived test lab, not production. Backups added ~20% to each instance's cost. Manual snapshots at the end of Phases 2 and 5 give enough recovery points. In production, scheduled backups would stay on. |
| D20 | **DNS answers and registers on the VPC only** on domain controllers | Leave the multi-homed defaults | Clients must only ever be given the DC's VPC address; the public one is firewalled (4.7, 4.8). |
| D21 | **DHCP bound to the VPC adapter, with no router option** | Default bindings; hand out a gateway | DHCP must never serve Vultr's public network, and each server already has its default gateway on the public adapter. |
| D22 | **Separate low-privilege account for DHCP dynamic DNS updates** | Let DHCP register records as the domain controller | On a DC, DHCP would otherwise create records with the DC's own highly privileged identity. |
| D23 | **Named Tier 0 admin account**; built-in Administrator is break-glass only | Keep using Administrator | Actions can be traced to a person, and the built-in account stays out of daily use. |
| D24 | **Enable the AD Recycle Bin at forest creation** | Enable it later | It can't recover objects deleted before it was turned on. Enabling it is irreversible. |
| D25 | **Block all new inbound traffic on the `Public` adapter** of Windows servers | Scope each allow rule to the VPC | Promotion and new roles add rules open to any source. One set of block rules covers present and future ones. |
| D26 | **Prefer the VPC adapter** by interface metric on multi-homed servers | Leave automatic metrics | Services that look up the server's own name should get the VPC address first. |
| D27 | **Admin and exception groups live in `Admin\Groups`**, outside the OUs identity admins can change | Keep every group together under `Groups` | Identity admins can change membership in `Groups\Roles`. If the privileged groups (`GG-Tier1-ServerAdmins` and the like) lived there, a help desk account could add itself to one. Verified: `t2-mpaul` gets "Insufficient access rights" adding itself to `GG-Tier1-ServerAdmins`. |
| D28 | **Delegate to `GG-Role-HelpDesk` and `GG-Role-IdentityAdmins` on specific OUs only** (`ACME\Users`, `ACME\Disabled\Users`, `ACME\Groups\Roles`), never on `ACME` or the domain root | Delegating higher up for simplicity | Rights inherit downward, so a higher grant reaches the `Admin` OU. Scoped delegation keeps admin accounts out of help desk reach; resetting `t0-mpaul` as `t2-mpaul` is denied. Help desk rights are scripted in `Set-AcmeDelegation.ps1`. Identity admin rights were set with the Delegation of Control wizard: *Create, delete, and manage user accounts* on `ACME\Users` and `ACME\Disabled\Users`, and *Modify the membership of a group* on `ACME\Groups\Roles`. `Set-AcmeDelegation.ps1` now also carries `dsacls` equivalents of these. |
| D29 | **Four separate accounts per admin** (user, `t2-`, `t1-`, `t0-`), with `t0-` in **Protected Users** and marked not delegatable | One admin account for everything | A compromised workstation should never expose a credential that controls servers or the domain. Protected Users blocks NTLM and credential caching, so Tier 0 sign-in uses Kerberos and DCs are reached by name. The built-in `Administrator` stays outside Protected Users as the break-glass account. |
| D30 | **Build OUs and groups with idempotent scripts** (`Build-AcmeOUs.ps1`, `Build-AcmeGroups.ps1`) | Create them by hand in ADUC | Repeatable and reviewable: a second run changes nothing (22 OUs, 27 groups, 18 nestings), and the whole structure can be rebuilt after teardown. |
| D31 | **Share data on a Block Storage volume**, not the OS disk | Store shares on FS01's `C:` drive | The data can be detached, resized, or moved to another server independently of the instance, and an OS rebuild doesn't touch it. Costs $1/month for 40 GB. |
| D32 | **Broad share permissions; NTFS controls access**, with ABE on `Departments` and `Home$` | Restrict access at the share level as well | Effective access is the more restrictive of the two, so one set of controls (NTFS, through DL groups) is simpler to manage and audit. ABE hides folders a user can't open, so users see only their own department and home folder. |
| D33 | **IT (`DL-FS01-Home-Manage`) has inheritable Modify on `Home`** | Create-folder-only rights at the root (stricter) | IT can open a user's home folder directly to help with their files. The stricter option would mean changing permissions before every support case. The accepted trade-off is that IT can read every home folder. |
| D34 | **FSRM 2 GB auto quota on home folders and an executable file screen on `Departments`** | No quotas or screens | One user can't fill the 40 GB volume, and department shares can't be used to store or spread programs. Verified: a `.bat` file is blocked. |
| D35 | **Run the PingCastle baseline as a normal user, before any hardening** | Run it as a domain admin, or after Phase 6 | A normal user shows what any compromised account can read about AD. Scanning before hardening gives the "before" score that Phases 6 and 10 are measured against. |
| D36 | **Join each machine with the tier that will manage it**: FS01 with `t1-`, workstations with `t2-` | Join everything with a Tier 0 account | Tier 0 credentials never touch member servers or workstations. |
| D37 | **Domain password policy: 14 characters, complexity, history 24, maximum age 90 days, lockout after 5 attempts for 15 minutes** (Default Domain Policy) | Maximum age of 365 days, or no expiry per NIST SP 800-63B | 90 days balances regular password changes against user frustration. Length, complexity and lockout make guessing impractical between changes. Fixes PingCastle finding A-MinPwdLen. |
| D38 | **Fine-grained password policy `PSO-Privileged`** for Domain Admins, `GG-Tier1-ServerAdmins` and `GG-Tier2-WorkstationAdmins`: 20 characters, maximum age 45 days, lockout 30 minutes | Admins on the domain policy; the plan's 180-day maximum age | Admin credentials are the most valuable target, so they get longer passwords and more frequent changes. 180 days would have let admins keep a password longer than normal users (90 days, D37). |
| D39 | **LAPS manages a custom local account, `acme-lapsadmin`**, not the built-in Administrator | LAPS managing the built-in Administrator (the plan's default note) | The built-in Administrator keeps its Vultr-generated password, so the Vultr web console still works as a break-glass way in. The cost is one extra local admin account on every machine. |
| D40 | **LAPS password encryption on, with one decryptor GPO per tier** (`GG-Tier2-WorkstationAdmins` for workstations, `GG-Tier1-ServerAdmins` for servers) | Encryption off; or one decryptor group for everything | Without encryption anyone with read permission sees the plaintext password in AD. One GPO can name only one decryptor, so there are two small GPOs. As a result, Domain Admins can't read workstation or server passwords, and each tier recovers its own machines. A password stored before the decryptor changed stays unreadable until the machine sets a new one (`Reset-LapsPassword`). |
| D41 | **Schema Admins membership only for the minutes needed to run `Update-LapsADSchema`** | Leave `t0-mpaul` in Schema Admins | The schema is changed once. Removing the membership straight away keeps Schema Admins empty apart from the built-in Administrator. |
| D42 | **Tier sign-in restrictions use *Deny log on through Remote Desktop Services* and *Deny log on locally*, with Preferences (action Update) for local group membership** | Also deny network logons across tiers; Restricted Groups (replaces membership) | In a cloud lab every sign-in is RDP, so these two are the practical control. Denying network logons breaks admin tooling and was left as a next step. *Update* adds members without removing the local `Administrator` and `acme-lapsadmin` accounts, which are the way back in. |
| D43 | **Block RDP drive and clipboard redirection on workstations and removable storage for users, each with an exception group** (`GG-Exception-ITWorkstations` containing `CL02$`, `GG-Exception-USBAllowed`) | Block for everyone, with no exceptions | In cloud desktops the RDP session is how data leaves. CL02 is the IT workstation and needs to move files. The exception is *Deny Apply group policy* on the GPO's Delegation tab, with Read kept. A computer exception only works after the computer restarts. |
| D44 | **Drive maps by Group Policy Preferences with item-level targeting**: `P:` Public for all, one `S:` item per department keyed on `GG-Dept-*` | Logon scripts; one letter per department | Preferences needs no script and updates the map automatically. A single `S:` letter keeps the experience the same for every department. |
| D45 | **Security baseline on `ACME\Computers`**: NLA, 1-hour disconnected-session limit, LLMNR off, 15-minute idle lock, authorized-use banner, NTLMv2 only, firewall on for all profiles | A looser baseline | This closes the usual poisoning and relay routes (LLMNR, legacy NTLM) and removed the PingCastle finding S-OldNtlm. |
| D46 | **Usernames: first initial + last name, letters a-z only, 18 characters, then the highest number in AD plus one** | First free number; random names | Reusing a gap could hand a new hire a former employee's name and leftover files. Eighteen characters leave room for a two-digit number inside the 20-character limit. Limit: a `-WhatIf` run can't see names it has not created. |
| D47 | **`DL-FS01-Home-Manage` has Full on the `Home$` share** (NTFS stays at Modify) | Keep the share at Change for everyone | Changing permissions over SMB needs Full at the share level, so ADUC and the Joiner script could not set permissions on new home folders. Only the identity admins get it, and NTFS still controls access to the files. |
| D48 | **Focus the lab on tech support work**: Active Directory, Group Policy, onboarding and offboarding, tickets and help articles | A longer, broader build | The lab is meant to support applications for tech support roles, and it bills for every day it runs. A small finished project is worth more than a large unfinished one. |

---

## 8. Security notes

- Vultr account protected with two-factor authentication.
- No secrets are committed to this repository: WireGuard private keys, SSH private keys, Windows Administrator/DSRM passwords and service secrets are stored in a password manager.
- `.gitignore` excludes `*.key`, `wg*.conf`, `.env`, logs and handoff files. WireGuard configs are committed only as redacted `*.example` templates.
- All sample data in `data/` is fictional.
- Public IPs, account names and resource IDs are removed or blurred in documentation and screenshots before publication.

### 8.1 Findings and fixes

| Date | Finding | Cause | Fix |
|---|---|---|---|
| 2026-12-03 | SSH private key saved with a `.pub` name, so it looked like the public key | Wrong file name typed at the `ssh-keygen` prompt | Key deleted and regenerated at the default path (`~/.ssh/id_ed25519`) |
| 2026-12-04 | GW01's WireGuard private key visible in a troubleshooting screenshot | Ran `cat` on the key file during debugging | Keys regenerated; screenshot not kept; private keys are never displayed now |
| 2026-12-04 | DC01 RDP (3389) and ping reachable from the internet with `fw-private` attached | The cloud firewall was not being applied to DC01, and Vultr's Windows image allows RDP from anywhere | Windows Firewall RDP and ping scoped to `10.10.10.0/24`; `fw-private` re-applied; external retest passes (4.4) |
| 2026-12-06 | `Resolve-DnsName` for DC01, run on DC01, listed its public IP | Appears to be the server answering locally about its own name (`Section: Question`) | No change needed: the DNS zone and a query to `10.10.10.10` returned only the VPC address |
| 2026-12-06 | Unbinding DHCP from the public adapter failed (Win32 error 87) | Likely because the adapter is DHCP-addressed, so there was no binding to remove | No change needed: `Get-DhcpServerv4Binding` listed only `VPC` |
| 2026-12-06 | DHCP warned that no DNS update credentials were configured (event 1056) | Default configuration on a domain controller | Added `svc-dhcpdns` as the update credential (D22) |
| 2026-12-06 | `dcdiag` reported DHCP errors and failed the DFSREvent and SystemLog tests | Events logged during setup | DHCP authorization, its groups, SYSVOL/NETLOGON shares and later success events checked. Re-run shows only DFSREvent, which counts the last 24 hours of events (8.3) |
| 2026-12-06 | DC01 Kerberos, LDAP, LDAPS and Global Catalog ports reachable from the internet after promotion | Promotion added allow rules for any source | Block rules on the `Public` adapter (D25), added to `Initialize-AcmeServer.ps1`; external retest passes (4.4) |
| 2026-12-06 | DC02 answered ping on its public IP | A second firewall rule allowed ping from any source | Rule limited, then `Public` adapter block rules applied (D25); retest passes (4.4) |
| 2026-12-07 | DC02's public IP registered in DNS | Multi-homed DC fix not fully applied to DC02 | Fix applied (4.7); both DNS servers return only the VPC address |
| 2026-12-07 | DHCP failover `CommunicationInterrupted`; DC02 listening on its public IP | Likely an address saved when the relationship was created, while the public address was preferred | Adapter metrics set (D26), relationship removed and recreated; state `Normal` |
| 2026-12-07 | `dcdiag` could not read DC02's event logs remotely | Remote Event Log Management firewall rules not enabled | Rules enabled, limited to `10.10.10.0/24` |
| 2026-12-08 | Identity admins' delegated rights were inherited into the `Admin` OU (seen as `<Inherited from parent>` in `dsacls`) | The Delegation of Control wizard was run on a higher-level container instead of `ACME\Users` | Entries removed with `dsacls <DN> /R`, wizard re-run on the three intended OUs; `dsacls` now shows no `IdentityAdmins` entries on `Admin` or `ACME` (D28) |
| 2026-12-11 | CL01's local Administrator locked out, even at the Vultr console | The domain lockout policy also applies to local accounts on domain members, and *Allow Administrator account lockout* was enabled | Waited out the 15-minute lockout; `acme-lapsadmin` and LAPS are now the managed way in (D39) |
| 2026-12-11 | LAPS event 10060: no password backed up | GPO backup directory was set to Azure AD, and the managed account was disabled | Set backup directory to Active Directory and enabled the account |
| 2026-12-11 | Tier 2 got `Unauthorized` reading a workstation LAPS password | Encryption was on with no authorized decryptor, so only Domain Admins could decrypt | Per-tier decryptor GPOs and a password reset (D40) |
| 2026-12-13 | CL02 still received the DataProtection GPO despite the exception | `GG-Exception-ITWorkstations` was empty, so CL02 was never exempt. The exception had also first been added to `AdminAccess`, and `GG-Exception-USBAllowed` had an extra Allow Write | Added `CL02$` to the group and restarted it; moved the exception to the right GPO; removed the stray Write permission. `gpresult` now shows the GPO filtered out for CL02 |
| 2026-12-17 | ADUC could not create a home folder ("no create access") | `Home$` gave non-admins only Change at the share level, which cannot set permissions over SMB | `DL-FS01-Home-Manage` given Full on the share (D47); the folder was then created with the 2 GB quota applied |
| 2026-12-27 | `corp.acme.internal` and `gc._msdcs` resolved only to DC01 | Netlogon is stopped from registering these records (4.7), and DC02's were never added by hand | Added both A records for `10.10.10.11`; each name now returns both DCs |

### 8.2 Open items

None. The lab is torn down.

### 8.3 Known limitations

These are accepted for a short-lived lab.

| Limitation | Detail |
|---|---|
| No final `dcdiag` before teardown | The last recorded runs (2026-12-06 and 2026-12-07) showed only the DFSREvent failure, from setup events. It was not confirmed to have cleared |
| Remaining PingCastle findings | A-AuditDC, A-LAPS-Joined-Computers, P-Delegated, P-SchemaAdmin, S-AesNotEnabled, A-HardenedPaths |
| Normal users can join up to 10 computers to the domain | `ms-DS-MachineAccountQuota` is at its default (S-ADRegistration) |
| Network logons across tiers are not denied | Denying them breaks admin tools (D42) |
| Manual local group memberships from Phase 5 remain on FS01, CL01 and CL02 | It was not confirmed that the GPOs alone provide the same access |
| Some GPO settings were not tested | HR and Sales drive maps, the USB registry value and the USB exception group |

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
| 2026-12-10 | Phase 5 complete. Added: <br>• FS01, CL01 and CL02 as running, with their IPs and OUs <br>• file services and workstations (4.9): NTFS matrix, shares, FSRM, access tests and PingCastle baseline <br>• FS01 exposure test <br>• naming conventions for file permission groups, hidden shares and computer OUs <br>• actual prices for FS01, the workstations and Block Storage; spend to date <br>• decision D13 filled in; D31–D36 <br>• PingCastle findings and Phase 6 GPO replacements as open items |
| 2026-12-11 | Redrew the current-state network diagram for the end of Phase 5 (2.2); the Phase 1 diagram is kept for comparison |
| 2026-12-11 | Phase 6 started: Group Policy Central Store created; domain password and lockout policy set (D37); `PSO-Privileged` for admin groups (D38) |
| 2026-12-13 | Phase 6 complete. Added: <br>• Group Policy baseline (4.10): LAPS with per-tier decryptors, tier sign-in restrictions, drive maps, data-leak controls with exception groups and the security baseline <br>• post-GPO PingCastle scan: 40 → 30, with the fixed and new findings <br>• decisions D39–D45 <br>• four Phase 6 findings in 8.1 <br>• updated open items, spend $33.06 and two conventions <br>• new file `gpo-baseline.md` |
| 2026-12-14 | Repo audit fixes: corrected the firewall (4.3) and FS01 administrator (4.9) statements; setup script stops on errors and re-enables its block rules; delegation script now includes identity admin rights; wording pass; updated the Remote Desktop row (4.9), merged a duplicate finding in 8.1 and removed unfilled placeholders (including the empty budget table) |
| 2026-12-17 | Engineering drive map verified. Phase 6 GPO testing closed and removed from open items. Not tested: HR and Sales drive maps (no test accounts), the CL01 clipboard and drive block, the USB `Deny_All` registry check and the USB exception group |
| 2026-12-17 | Phase 7 started: username and CSV validation code, test data, `Home$` share change (D47) and decisions D46 and D47 |
| 2026-12-24 | Scope focused on tech support work (D48). Remaining phases are now 7 to 9; open items split into open and accepted (8.2, 8.3); one network diagram kept (D18); spend updated |
| 2026-12-27 | Phase 8 complete: six simulated tickets, help articles KB-001 to KB-003, and the DC02 DNS finding (8.1). Phase 9 started: tests fail with a nonzero exit and run in GitHub Actions on every push |
| 2026-12-29 | README and demo video added; status and final spend ($126.64) updated |
| 2026-12-29 | All Vultr resources destroyed. The final `dcdiag` was not run, so it moved from open items to known limitations (8.2, 8.3) |
