function New-AcmeUsername {
    param(
        [Parameter(Mandatory)] [string]   $FirstName,
        [Parameter(Mandatory)] [string]   $LastName,
        [string] $Server = "DC01"
    )

    # Step A: first initial + last name, lowercase, letters a-z only

    function ConvertToAscii($s) {
        $s.Normalize('FormD').ToLowerInvariant() -replace '[^a-z]', ''
    
    }
    
    $FirstName = ConvertToAscii $FirstName
    $LastName = ConvertToAscii $LastName

    $base = $FirstName.Substring(0,1) + $LastName

    # Step B: cut to 18 characters, leaving room for a 2-digit number
    if ($base.Length -gt 18){
        $base = $base.Substring(0,18)
    }

    # Step C: find the highest number already used, then return the next name
    $taken = (Get-ADUser -Filter "SamAccountName -like '$base*'" -Server $Server).SamAccountName

    $numbers = foreach ($name in $taken) {
        if ($name -match "^$base(\d*)$") {
            if ($Matches[1]) { [int]$Matches[1] } else { 1 }
        }
        }

    if (-not $numbers) { return $base }
    "$base$(($numbers | Measure-Object -Maximum).Maximum + 1)"

    
    # shortcut: only sees users that already exist in AD, so under -WhatIf two identical names both get the
    # same username. Upgrade by passing the names already handed out in the batch (a -Reserved list).
}