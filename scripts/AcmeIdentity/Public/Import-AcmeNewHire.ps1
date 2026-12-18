function Import-AcmeNewHire {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)] [string] $Path,      # the CSV
        [Parameter(Mandatory)] [string] $Ticket     # e.g. REQ-1001, for the log
    )

    # 1. Load the config and the CSV
    $config = Import-PowerShellDataFile (Join-Path $PSScriptRoot '..\config\AcmeConfig.psd1')
    $rows   = Import-Csv -Path $Path -Encoding UTF8

    # 2. Validate. Bad rows are already reported with a warning by Test-AcmeHireRow.
    $checked = Test-AcmeHireRow -Row $rows -Config $config

    # 3. Walk the good rows. -WhatIf prints each action and changes nothing.
    $planned = 0; $failed = 0
    foreach ($r in $checked) {
        if (-not $r.IsValid) { $failed++; continue }

        $username = New-AcmeUsername -FirstName $r.FirstName -LastName $r.LastName
        if ($PSCmdlet.ShouldProcess("$username ($($r.Department))", 'Create user')) {
            # stage 3 (real creation) goes here
        }
        $planned++
    }

    Write-Host "Ticket $Ticket : $planned to create, $failed rejected"
}