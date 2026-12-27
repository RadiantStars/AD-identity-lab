# KB-001: Unlock an account or reset a password

Confirm the caller's identity before either fix.

## Symptoms

- "The user account has been locked due to too many sign in or password change attempts" (locked)
- The user has forgotten their password (reset)

## Cause

- **Locked:** too many wrong passwords. This can be typing, or an old password saved on a device or session.
- **Forgotten:** nothing is wrong with the account.

## Fix

Run on the IT workstation, with an account that has help desk rights. Replace `jsmith` with the username.

Locked:

```powershell
Get-ADUser jsmith -Properties LockedOut, AccountLockoutTime, LastBadPasswordAttempt
Unlock-ADAccount -Identity jsmith
```

Forgotten:

```powershell
Set-ADAccountPassword -Identity jsmith -Reset -NewPassword (Read-Host "Temp password" -AsSecureString)
Set-ADUser -Identity jsmith -ChangePasswordAtLogon $true
```

Give the temporary password by a trusted route, never in the ticket. Remote Desktop with Network Level Authentication cannot do the forced change, so the first sign-in has to be at the console.

## How to check it worked

- `Search-ADAccount -LockedOut` no longer lists the user.
- The user signs in and reaches the desktop.
- If the account locks again, find the source: event 4740 on the domain controllers names the computer.
