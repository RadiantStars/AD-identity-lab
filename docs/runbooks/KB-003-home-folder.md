# KB-003: Home folder can't be created

## Symptoms

- Active Directory Users and Computers reports "no create access" when you set a home folder
- A script creates the account but fails on the folder with "No mapping between account names and security IDs"

## Cause

- **No create access:** the `Home$` share gave non-admins only Change. Setting folder permissions over the network needs Full on the share.
- **No mapping:** `icacls` tried to look up a new account before it had replicated.

## Fix

- On the file server, give `DL-FS01-Home-Manage` **Full** on the `Home$` share. NTFS permissions still control access to the files.
- In scripts, set the permission with the account's SID, which needs no lookup. See `scripts/AcmeIdentity/Private/Grant-AcmeFolderAccess.ps1`.

## How to check it worked

The folder exists under `\\FS01\Home$`, the user has Modify on it, and `H:` appears when they sign in.
