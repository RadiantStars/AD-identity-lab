function Test-AcmeHireRow {
    param(
        [Parameter(Mandatory)] [object[]] $Row,        # rows from Import-Csv
        [Parameter(Mandatory)] [hashtable] $Config     # from Import-PowerShellDataFile
    )

    # 1. Check the required columns exist. Fail the whole file if any is missing.
    #    EmployeeID, FirstName, LastName, Department
    $expected = 'EmployeeID','FirstName','LastName','Department','Title','ManagerEmployeeID','StartDate'

    $actual = $Row[0].PSObject.Properties.Name

    $missing = $expected | Where-Object { $_ -notin $actual }

    if ($missing) { throw "CSV is missing columns: $($missing -join ', ')" }

    # 2. For each row, check:
    #    - every column except ManagerEmployeeID is not blank
    #    - Department is a key in $Config.Departments
    # 3. Output one object per row: the row, plus IsValid and a Reason ('' when valid)

    $line = 1   # header is line 1
    foreach ($item in $Row) {
        $line++
        $blank = $item.PSObject.Properties | Where-Object { $_.Name -ne 'ManagerEmployeeID' -and [string]::IsNullOrWhiteSpace($_.Value) }

        $reason = ''
        if ($blank) { $reason = "blank value in $($blank.Name -join ', ')" }
        elseif (-not $Config.Departments.ContainsKey($item.Department)) { $reason = "unknown department '$($item.Department)'" }

        if ($reason) { Write-Warning "Line ${line}: $reason" }

        $item | Add-Member -NotePropertyName IsValid -NotePropertyValue (-not $reason) -PassThru |
                Add-Member -NotePropertyName Reason  -NotePropertyValue $reason -PassThru
    }
}