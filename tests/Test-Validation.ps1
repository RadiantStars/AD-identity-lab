$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../scripts/AcmeIdentity/Private/Test-AcmeHireRow.ps1"
$cfg  = Import-PowerShellDataFile "$PSScriptRoot/../scripts/AcmeIdentity/config/AcmeConfig.psd1"
$rows = Import-Csv "$PSScriptRoot/../data/new-hires.csv" -Encoding UTF8

$result = Test-AcmeHireRow -Row $rows -Config $cfg
$bad = $result | Where-Object { -not $_.IsValid }

$bad | ForEach-Object { "$($_.EmployeeID): $($_.Reason)" }
if (($bad.EmployeeID -join ',') -eq '1203,1204,1205' -and $result.Count -eq 47) { 'PASS' } else { 'FAIL'; exit 1 }