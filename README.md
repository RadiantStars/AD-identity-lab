# AD-identity-lab

A small company's Active Directory, built from scratch on Windows Server 2025, with PowerShell onboarding and offboarding and worked help desk tickets.

"Acme Corp", its staff and every ticket are made up for this lab.

## Demo

[![Demo video: a new hire's drives mapped at first sign-in](docs/screenshots/phase09-demo-video.png)](https://youtu.be/oqMefs6GAgI)

[Watch the demo on YouTube](https://youtu.be/oqMefs6GAgI) (4 min 21 s): network overview, onboarding a new hire, their first sign-in, automated tests and help desk tickets.

## Network

![Network diagram](docs/screenshots/phase05-network-diagram.png)

## What I built

- Two domain controllers (DNS, DHCP failover), a file server and two workstations, reachable only through a WireGuard VPN
- OUs, role-based groups (AGDLP), separate admin accounts and limited help desk rights
- Department shares, home folder quotas and drive maps
- Group Policy hardening and Windows LAPS
- A PowerShell module that onboards from an HR CSV and offboards by username, run without Domain Admin
- Tests that run on every push with GitHub Actions

## Results

| Measure | Result |
|---|---|
| Scripted onboarding | 43 accounts in 37.4 s, 0 failed, 3 bad rows rejected, 1 skipped |
| Manual account creation, for reference | 1 min 24 s per user (average of 3) |
| Running the same import again | 0 created |
| PingCastle risk score | 40 → 30 |
| Simulated help desk tickets | 6 |
| Total cloud cost | $126.64 |

## Help desk

| Ticket | Problem |
|---|---|
| [#7](../../issues/7) | Account locked out |
| [#8](../../issues/8) | Forgotten password |
| [#9](../../issues/9) | S: drive disappeared |
| [#10](../../issues/10) | PC can't find the domain |
| [#11](../../issues/11) | Trust relationship failed |
| [#12](../../issues/12) | Employee terminated |

Help articles: [unlock or reset](docs/runbooks/KB-001-unlock-or-reset.md) · [LAPS password](docs/runbooks/KB-002-laps-password.md) · [home folder](docs/runbooks/KB-003-home-folder.md)

## Screenshots

**A second run of the import creates nothing**

![Second import run](docs/screenshots/phase07-second-run.png)

**A new hire's drives, mapped at first sign-in**

![New hire drives](docs/screenshots/phase07-new-hire-drives.png)

**A leaver: disabled, groups removed and saved**

![Leaver proof](docs/screenshots/phase07-leaver-proof.png)

**Ticket #11: trust relationship failed, then repaired**

![Trust error](docs/screenshots/phase08-ticket5-trust-failed.png)

![Secure channel repaired](docs/screenshots/phase08-ticket5-repair.png)

**Domain health check after hardening**

![PingCastle score](docs/screenshots/phase06-pingcastle-post-gpo.png)

## Run the scripts

On a domain-joined admin workstation with RSAT, from the repo folder. The domain, OUs and share paths are in [`AcmeConfig.psd1`](scripts/AcmeIdentity/config/AcmeConfig.psd1).

```powershell
Import-Module .\scripts\AcmeIdentity -Force

# -WhatIf shows what would happen and changes nothing
Import-AcmeNewHire -Path .\data\new-hires.csv -Ticket REQ-1001 -WhatIf
Disable-AcmeUser -Identity jsmith -Ticket INC-1001 -WhatIf
```

Tests need no domain: run any `tests\Test-*.ps1`.

## More detail

[Design and decisions](docs/design.md) · [Group Policy baseline](docs/gpo-baseline.md)
