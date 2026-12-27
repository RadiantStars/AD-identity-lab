# KB-002: LAPS password missing or unreadable

LAPS keeps a different local administrator password on each computer, stored in AD.

## Symptoms

- `Get-LapsADPassword CL01 -AsPlainText` returns no password, or `Unauthorized`
- Event 10060 in the computer's LAPS event log

## Cause

Both of these happened in this lab:

- **No password:** the policy's backup directory was set to Azure AD instead of Active Directory, and the managed account was disabled.
- **Unauthorized:** password encryption was on with no authorized decryptor, so only Domain Admins could read it.

## Fix

- In the LAPS Group Policy, set the backup directory to **Active Directory** and make sure the managed account is enabled.
- In the same policy, set the authorized password decryptor to the group that supports that tier of computer.
- On the affected computer, apply the policy and create a new password:

```powershell
gpupdate /force
Reset-LapsPassword
```

## How to check it worked

Run `Get-LapsADPassword <computer> -AsPlainText` as a help desk account. It returns a password and an expiry time. Do not paste or screenshot the password.
