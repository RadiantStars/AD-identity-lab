function Write-AcmeLog {
    param(
        [Parameter(Mandatory)] [string] $LogPath,
        [Parameter(Mandatory)] [string] $Ticket,
        [Parameter(Mandatory)] [string] $Action,
        [Parameter(Mandatory)] [string] $Target,
        [Parameter(Mandatory)] [string] $Result      # never put a password here
    )

    if ($WhatIfPreference) { return }                # a dry run changes nothing, not even the log

    if (-not (Test-Path $LogPath)) { New-Item -ItemType Directory -Path $LogPath -ErrorAction Stop | Out-Null }

    [pscustomobject]@{
        Time     = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
        Operator = "$env:USERDOMAIN\$env:USERNAME"
        Ticket   = $Ticket
        Action   = $Action
        Target   = $Target
        Result   = $Result
    } | Export-Csv -Path "$LogPath\$(Get-Date -Format 'yyyy-MM-dd').csv" -Append -NoTypeInformation -Encoding UTF8 -ErrorAction Stop
}
