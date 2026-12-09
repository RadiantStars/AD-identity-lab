function New-OUIfMissing {
    param([string]$Name, [string]$Path)
    if (-not (Get-ADOrganizationalUnit -Filter "Name -eq '$Name'" -SearchBase $Path -SearchScope OneLevel)) {
        New-ADOrganizationalUnit -Name $Name -Path $Path
        Write-Host "Created OU=$Name,$Path"
    }
}

$ErrorActionPreference = 'Stop'          # stop if a parent fails to create
$domain = "DC=corp,DC=acme,DC=internal"

New-OUIfMissing -Name "ACME" -Path $domain
$acme = "OU=ACME,$domain"

New-OUIfMissing -Name "Admin" -Path $acme
foreach ($name in "Tier0", "Tier1", "Tier2", "Groups") {
    New-OUIfMissing -Name $name -Path "OU=Admin,$acme"
}

New-OUIfMissing -Name "Computers" -Path $acme
foreach ($name in "Servers","Workstations") {
    New-OUIfMissing -Name $name -Path "OU=Computers,$acme"
}

New-OUIfMissing -Name "Groups" -Path $acme
foreach ($name in "Roles","Resources") {
    New-OUIfMissing -Name $name -Path "OU=Groups,$acme"
}

New-OUIfMissing -Name "ServiceAccounts" -Path $acme

New-OUIfMissing -Name "Users" -Path $acme
foreach ($name in "Engineering","Finance","HR","IT","Sales" ) {
    New-OUIfMissing -Name $name -Path "OU=Users,$acme"
}

New-OUIfMissing -Name "Disabled" -Path $acme
foreach ($name in "Users","Computers" ) {
    New-OUIfMissing -Name $name -Path "OU=Disabled,$acme"
}