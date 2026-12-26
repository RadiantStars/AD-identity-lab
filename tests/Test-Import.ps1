# Runs the real Joiner against fake AD and file commands, so it needs no domain
Get-ChildItem "$PSScriptRoot/../scripts/AcmeIdentity/Private/*.ps1", "$PSScriptRoot/../scripts/AcmeIdentity/Public/*.ps1" | ForEach-Object { . $_.FullName }

$script:new = @(); $script:groups = 0; $script:logged = @(); $script:granted = @()
function Get-ADUser {
    param($Filter, $Server)
    if ($Filter -eq 'EmployeeID -eq $id' -and $id -eq '1000') { 'already there' }
}
function New-ADUser {
    param($SamAccountName, $Path, $Name, [switch]$PassThru, [Parameter(ValueFromRemainingArguments)]$Rest)
    if ($SamAccountName -eq 'gfail') { throw 'simulated failure' }
    $script:new += [pscustomobject]@{ Sam = $SamAccountName; Path = $Path }
    [pscustomobject]@{ SID = [pscustomobject]@{ Value = 'S-1-5-21-1' } }
}
function Add-ADGroupMember { param($Identity, $Members, $Server) $script:groups++ }
function Set-ADUser { param($Identity, $HomeDirectory, $HomeDrive, $Server) }
function Test-Path { param($Path) $Path -like '*ITLogs*' }
function New-Item { param($ItemType, $Path) }
function Grant-AcmeFolderAccess { param($Path, $Sid) $script:granted += "$Path=$($Sid.Value)" }
function Export-Csv { param($Path, [switch]$Append, [switch]$NoTypeInformation, $Encoding, [Parameter(ValueFromPipeline)]$InputObject) process { $script:logged += $InputObject } }

$csv = [IO.Path]::GetTempFileName()
@'
EmployeeID,FirstName,LastName,Department,Title,ManagerEmployeeID,StartDate
1000,Priya,Raman,Engineering,Manager,,2027-01-04
1001,Ava,Martinez,Finance,Accountant,,2027-01-11
1002,Gail,Fail,HR,Recruiter,,2027-01-11
1003,Omar,Farouk,,Technician,,2027-01-11
'@ | Set-Content $csv

$failed = 0
function Check($ok, $what) { if (-not $ok) { Write-Host "FAIL: $what" -ForegroundColor Red; $script:failed++ } }

Import-AcmeNewHire -Path $csv -Ticket T-1 -WhatIf 3>$null
Check ($script:new.Count -eq 0 -and $script:logged.Count -eq 0) '-WhatIf changes nothing'

$screen = Import-AcmeNewHire -Path $csv -Ticket T-1 3>$null 6>&1 | Out-String
Check ($script:new.Count -eq 1 -and $script:new[0].Sam -eq 'amartinez') 'only the new, valid, working hire is created'
Check ($script:new[0].Path -like 'OU=Finance,*') 'department OU'
Check ($script:groups -eq 1) 'department group added'
Check ($script:granted -like '*amartinez=S-1-5-21-1') 'home folder granted to the new SID'
Check ($screen -match '1 created, 1 skipped, 1 failed, 1 rejected') 'summary counts'

$password = [regex]::Match($screen, 'amartinez\s+temporary password: (\S+)').Groups[1].Value
Check ($password.Length -eq 20) '20-character password shown on screen'
Check (-not (($script:logged | Out-String -Width 500).Contains($password))) 'password is never logged'

Remove-Item $csv
if ($failed) { exit 1 }
Write-Host 'All tests passed' -ForegroundColor Green
