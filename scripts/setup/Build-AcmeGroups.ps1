function New-GroupIfMissing {
    param([string]$Name, [string]$Scope, [string]$Path)
    if (-not (Get-ADGroup -Filter "Name -eq '$Name'")) {
        New-ADGroup -Name $Name -GroupScope $Scope -Path $Path
        Write-Host "Created group $Name"
    }
}

function Add-MemberIfMissing {
    param([string]$Group, [string]$Member)
    if ((Get-ADGroupMember -Identity $Group).Name -notcontains $Member) {
        Add-ADGroupMember -Identity $Group -Members $Member
        Write-Host "Added $Member to $Group"
    }
}


$ErrorActionPreference = 'Stop'
$acme      = "OU=ACME,DC=corp,DC=acme,DC=internal"
$roles     = "OU=Roles,OU=Groups,$acme"
$resources = "OU=Resources,OU=Groups,$acme"
$admin     = "OU=Groups,OU=Admin,$acme"
$depts     = "Engineering", "Finance", "HR", "IT", "Sales"

foreach ($dept in $depts) {
    New-GroupIfMissing -Name "GG-Dept-$dept" -Scope Global -Path $roles
}

New-GroupIfMissing -Name "GG-Role-Executives" -Scope Global -Path $roles

New-GroupIfMissing -Name "GG-Role-HelpDesk" -Scope Global -Path $admin

New-GroupIfMissing -Name "GG-Role-IdentityAdmins" -Scope Global -Path $admin

New-GroupIfMissing -Name "GG-Tier1-ServerAdmins" -Scope Global -Path $admin

New-GroupIfMissing -Name "GG-Tier2-WorkstationAdmins" -Scope Global -Path $admin

New-GroupIfMissing -Name "GG-Exception-USBAllowed" -Scope Global -Path $admin

New-GroupIfMissing -Name "GG-Exception-ITWorkstations" -Scope Global -Path $admin

foreach ($dept in $depts){
    New-GroupIfMissing -Name "DL-FS01-$dept-RW" -Scope DomainLocal -Path $resources
}

foreach ($dept in $depts){
    New-GroupIfMissing -Name "DL-FS01-$dept-RO" -Scope DomainLocal -Path $resources
}

New-GroupIfMissing -Name "DL-FS01-Public-RW" -Scope DomainLocal -Path $resources

New-GroupIfMissing -Name "DL-FS01-Home-Manage" -Scope DomainLocal -Path $resources

New-GroupIfMissing -Name "DL-FS01-ITLogs-RW" -Scope DomainLocal -Path $resources

foreach ($perm in "RW", "RO" ){

    New-GroupIfMissing -Name "DL-FS01-Reports-$perm" -Scope DomainLocal -Path $resources


}


foreach ($dept in $depts){
    Add-MemberIfMissing -Group "DL-FS01-$dept-RW" -Member "GG-Dept-$dept"
    Add-MemberIfMissing -Group "DL-FS01-$dept-RO" -Member "GG-Role-Executives"
    Add-MemberIfMissing -Group "DL-FS01-Public-RW" -Member "GG-Dept-$dept"
}

Add-MemberIfMissing -Group "DL-FS01-Home-Manage" -Member "GG-Role-IdentityAdmins"
Add-MemberIfMissing -Group "DL-FS01-ITLogs-RW" -Member "GG-Role-IdentityAdmins"
Add-MemberIfMissing -Group "DL-FS01-Reports-RO" -Member "GG-Dept-IT"