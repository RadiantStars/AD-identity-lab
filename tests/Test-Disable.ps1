# Runs the real Leaver against fake AD and file commands, so it needs no domain
Get-ChildItem "$PSScriptRoot/../scripts/AcmeIdentity/Private/*.ps1", "$PSScriptRoot/../scripts/AcmeIdentity/Public/*.ps1" | ForEach-Object { . $_.FullName }

$script:did = @(); $script:logged = @(); $script:saved = ''
function Get-ADUser {
    param($Identity, $Properties, $Server)
    $ou = if ($Identity -eq 'boss') { 'OU=Tier0,OU=Admin,DC=x' } else { 'OU=Sales,OU=Users,OU=ACME,DC=corp,DC=acme,DC=internal' }
    [pscustomobject]@{ DistinguishedName = "CN=$Identity,$ou"; MemberOf = 'CN=GG-Dept-Sales', 'CN=Locked-Group' }
}
function Disable-ADAccount { param($Identity, $Server) $script:did += 'disable' }
function Set-ADAccountPassword { param($Identity, [switch]$Reset, $NewPassword, $Server) $script:did += 'reset' }
function Remove-ADGroupMember {
    [CmdletBinding(SupportsShouldProcess)] param($Identity, $Members, $Server)
    if ($Identity -eq 'CN=Locked-Group') { throw 'Insufficient access rights' }
    $script:did += "remove $Identity"
}
function Set-ADUser { param($Identity, $Description, $Server) $script:did += 'describe' }
function Move-ADObject { param($Identity, $TargetPath, $Server) $script:did += 'move' }
function Test-Path { param($Path) $true }
function Set-Content { param($Path, $Encoding, [Parameter(ValueFromPipeline)]$Value) process { $script:saved += $Value } }
function Export-Csv { param($Path, [switch]$Append, [switch]$NoTypeInformation, $Encoding, [Parameter(ValueFromPipeline)]$InputObject) process { $script:logged += $InputObject } }

$failed = 0
function Check($ok, $what) { if (-not $ok) { Write-Host "FAIL: $what" -ForegroundColor Red; $script:failed++ } }

Disable-AcmeUser -Identity jdoe -Ticket T-1 -WhatIf
Check ($script:did.Count -eq 0 -and -not $script:saved -and $script:logged.Count -eq 0) '-WhatIf changes nothing'

try { Disable-AcmeUser -Identity boss -Ticket T-1; Check $false 'admin account is refused' } catch { }
Check ($script:did.Count -eq 0) 'nothing done to the admin account'

Disable-AcmeUser -Identity jdoe -Ticket T-1 3>$null 6>$null
Check (($script:did -join ',') -eq 'disable,reset,remove CN=GG-Dept-Sales,describe,move') 'steps and order'
Check ($script:saved -like '*GG-Dept-Sales*Locked-Group*') 'groups saved before removal'
Check (@($script:logged | Where-Object Result -like 'NEEDS ESCALATION*').Count -eq 1) 'escalation logged and the rest still done'

if ($failed) { exit 1 }
Write-Host 'All tests passed' -ForegroundColor Green
