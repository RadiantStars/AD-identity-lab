# tests/Try-Import.ps1  (a scratch file you can delete later)
Get-ChildItem "$PSScriptRoot/../scripts/AcmeIdentity/Private/*.ps1","$PSScriptRoot/../scripts/AcmeIdentity/Public/*.ps1" | ForEach-Object { . $_.FullName }
Import-AcmeNewHire -Path "$PSScriptRoot/../data/new-hires.csv" -Ticket REQ-1001 -WhatIf