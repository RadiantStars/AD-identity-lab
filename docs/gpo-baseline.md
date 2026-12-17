# GPO baseline

Group Policy objects for the `corp.acme.internal` lab (Phase 6). Each GPO has one purpose and is linked as low in the OU tree as makes sense. Each section's *Verified* line says what was and was not tested. Edited as `t0-mpaul` in GPMC on DC01. The Group Policy templates come from a Central Store in SYSVOL.

Last updated: 2026-12-17.

## Summary

| GPO | Linked to | Purpose |
|---|---|---|
| Default Domain Policy | Domain root | Password and lockout policy for everyone |
| `PSO-Privileged` (fine-grained policy, not a GPO) | Domain Admins, `GG-Tier1-ServerAdmins`, `GG-Tier2-WorkstationAdmins` | Stricter password rules for admins |
| `ACME-C-All-LAPS` | `ACME\Computers` | Windows LAPS: unique, rotating local admin password per machine |
| `ACME-C-Workstations-LAPSDecrypt` | `ACME\Computers\Workstations` | Only Tier 2 can decrypt workstation LAPS passwords |
| `ACME-C-Servers-LAPSDecrypt` | `ACME\Computers\Servers` | Only Tier 1 can decrypt server LAPS passwords |
| `ACME-C-Workstations-AdminAccess` | `ACME\Computers\Workstations` | Tier 2 = local admins; Domain Users may RDP; Tier 0 and Tier 1 denied sign-in |
| `ACME-C-Servers-AdminAccess` | `ACME\Computers\Servers` | Tier 1 = local admins; Tier 0 and Tier 2 denied sign-in |
| `ACME-C-Workstations-DataProtection` | `ACME\Computers\Workstations` | Block RDP drive and clipboard redirection (exception: `GG-Exception-ITWorkstations`) |
| `ACME-U-Users-DriveMaps` | `ACME\Users` | `P:` Public for all, `S:` department share by group |
| `ACME-U-Users-USBBlock` | `ACME\Users` | Deny removable storage (exception: `GG-Exception-USBAllowed`) |
| `ACME-C-All-SecurityBaseline` | `ACME\Computers` | NLA, LLMNR off, NTLMv2 only, idle lock, banner, firewall on |

Not yet created (later phases): `ACME-C-DC-Hardening` (Phase 10) and `ACME-C-All-AuditPolicy` (Phase 9).

## Details

### Default Domain Policy
- **Settings:** minimum length 14, complexity on, history 24, maximum age 90 days, minimum age 1 day, lockout after 5 attempts for 15 minutes, counter reset after 15 minutes, *Allow Administrator account lockout* enabled.
- **Why:** the plan's 8-character default fails PingCastle's A-MinPwdLen check. 90 days was my choice: long enough not to annoy users, short enough to limit exposure.
- **Gotcha:** account policies set here also apply to the **local** accounts on domain members. A few failed local sign-ins locked CL01's local Administrator for 15 minutes.
- **Verified:** `Get-ADDefaultDomainPasswordPolicy` on DC01 shows every value.

### PSO-Privileged
- **Settings:** length 20, maximum age 45 days, history 24, lockout 5 attempts for 30 minutes.
- **Why:** admin passwords are worth more to an attacker, so they get stricter rules than normal users. The plan's 180 days would have given admins a longer lifetime than users, so I used 45.
- **Verified:** `Get-ADUserResultantPasswordPolicy` shows `PSO-Privileged` for `t0-mpaul`, `t1-mpaul` and `t2-mpaul`.

### ACME-C-All-LAPS and the decryptor GPOs
- **Settings:** backup directory Active Directory; password 20 characters with all character classes, age 30 days; LAPS manages a custom local account `acme-lapsadmin`; password encryption on.
- **Decryptors:** *Configure authorized password decryptors* takes one group per GPO, so there is one small GPO per tier. Workstations: `GG-Tier2-WorkstationAdmins`. Servers: `GG-Tier1-ServerAdmins`.
- **AD permissions:** `Set-LapsADComputerSelfPermission` on both OUs, and `Set-LapsADReadPasswordPermission` for the matching tier.
- **Why:** a unique local admin password on every machine stops one stolen password from working everywhere (lateral movement, pass-the-hash). The custom account leaves the built-in Administrator and its Vultr password as a break-glass way in.
- **Verified:** Tier 2 reads the CL01 and CL02 passwords, Tier 1 reads FS01's, and a normal user gets nothing. Domain Admins can no longer decrypt either tier's passwords once the decryptors are set. That is by design.

### ACME-C-Workstations-AdminAccess and ACME-C-Servers-AdminAccess
- **Settings (Preferences, action Update):** workstations add `GG-Tier2-WorkstationAdmins` to Administrators and `Domain Users` to Remote Desktop Users; servers add `GG-Tier1-ServerAdmins` to Administrators.
- **Settings (User Rights Assignment):** *Deny log on through Remote Desktop Services* and *Deny log on locally*. Workstations deny Domain Admins, Enterprise Admins, Schema Admins and `GG-Tier1-ServerAdmins`. Servers deny the same three admin groups plus `GG-Tier2-WorkstationAdmins`.
- **Why:** in a cloud lab every sign-in is an RDP sign-in, so these deny rules are the main tiering control.
- **Limit:** network logons across tiers are not denied. That keeps the lab workable and is a next step.
- **Verified:** on CL01 the GPO applies, Tier 2 is a local admin, and `t0-mpaul` is refused. On FS01 the GPO applies, Tier 1 is a local admin, and `t0-mpaul` and `t2-mpaul` are refused. `t1`/`t2` sign-in tests on CL01 were checked by hand without screenshots.

### ACME-C-Workstations-DataProtection
- **Settings:** *Do not allow drive redirection* and *Do not allow Clipboard redirection* both enabled. The Delegation tab denies *Apply group policy* to `GG-Exception-ITWorkstations` (CL02, the IT workstation).
- **Why:** in cloud desktops the easiest way for data to leave is through the RDP session.
- **Verified:** `gpresult` on CL01 lists the GPO, and `fDisableCdm` and `fDisableClip` are both `1`. On CL02, `gpresult` shows the GPO filtered out (*Denied (Security)*) once `CL02$` is a member of `GG-Exception-ITWorkstations` and the machine has restarted; the group was empty at first, so the exception did not work until then. With the exception working, CL02 shows the RDP-redirected laptop drive; the matching block on CL01 and the clipboard behaviour were **not** tested.

### ACME-U-Users-DriveMaps
- **Settings:** `P:` `\\FS01\Public` for everyone. `S:` is one item per department (`Finance`, `Engineering`, `HR`, `IT`, `Sales`) with item-level targeting on the matching `GG-Dept-*` group.
- **Why:** users get the right drives automatically, and access is still controlled by the NTFS and share permissions from Phase 5.
- **Verified:** `test.finance` on CL01 gets `P:` and the Finance `S:`, `test.eng` gets `P:` and the Engineering `S:`, and `mpaul` on CL02 gets `P:` and the IT `S:`. HR and Sales were **not** tested (no test accounts).

### ACME-U-Users-USBBlock
- **Settings:** *All Removable Storage classes: Deny all access* enabled. The Delegation tab denies *Apply group policy* to `GG-Exception-USBAllowed`.
- **Why:** closes the removable-media route for physical or pass-through devices.
- **Verified:** the setting is visible in the editor. The registry value `HKCU\...\RemovableStorageDevices\Deny_All` and the exception were **not** tested. Cloud VMs have no USB ports.

### ACME-C-All-SecurityBaseline
| Setting | Value |
|---|---|
| Require NLA for remote connections | Enabled |
| Time limit for disconnected sessions | 1 hour |
| Turn off multicast name resolution (LLMNR) | Enabled |
| Interactive logon: machine inactivity limit | 900 seconds |
| Interactive logon: message title and text | `Authorized Use Only` / *This system is for authorized users only. Activity is monitored* |
| Network security: LAN Manager authentication level | Send NTLMv2 response only. Refuse LM & NTLM |
| Windows Defender Firewall, Domain/Private/Public | On |

- **Why:** NLA makes clients authenticate before getting a session. LLMNR and legacy NTLM are the usual targets for poisoning and relay attacks. The idle lock and session limit reduce exposure on unattended machines.
- **Verified:** `gpresult` on CL01 lists the GPO and the sign-in banner appears. The other settings are confirmed in the editor but not individually tested.

## Evidence and backups
- Key screenshots are in [`screenshots/`](screenshots/). The full set is kept with the lab journal, outside this repository.
- GPO HTML report and backups: `ACME-GPO-Report.html` and `GPO-Backup` (exported from DC01 with `Get-GPOReport -All` and `Backup-GPO -All`).
