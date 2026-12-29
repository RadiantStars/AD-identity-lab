$ErrorActionPreference = 'Stop'
# Dot-source the function so the tests can call it
. "$PSScriptRoot/../scripts/AcmeIdentity/Private/New-AcmeUsername.ps1"

# Fake AD lookup: this laptop has no AD module. The function sees these accounts as existing.
function Get-ADUser {
    param($Filter, $Server)
    'jsmith', 'jsmith3', 'jsmithson' | ForEach-Object { [pscustomobject]@{ SamAccountName = $_ } }
}

$failed = 0
function Check($got, $want) {
    if ($got -ne $want) { Write-Host "FAIL: got '$got', wanted '$want'" -ForegroundColor Red; $script:failed++ }
}

Check (New-AcmeUsername José Hernández)  'jhernandez'
Check (New-AcmeUsername Liam "O'Brien")  'lobrien'
Check (New-AcmeUsername John Smith)      'jsmith4'          # highest existing is 3, and jsmithson is ignored
Check ((New-AcmeUsername Alexandra Featherstonehaugh-Worthington).Length) 18

if ($failed) { exit 1 }
Write-Host 'All tests passed' -ForegroundColor Green
