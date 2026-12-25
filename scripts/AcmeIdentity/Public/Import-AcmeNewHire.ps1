function Import-AcmeNewHire {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)] [string] $Path,      # the CSV
        [Parameter(Mandatory)] [string] $Ticket     # e.g. REQ-1001, for the log
    )

    # 1. Load the config and the CSV
    $config = Import-PowerShellDataFile (Join-Path $PSScriptRoot '..\config\AcmeConfig.psd1')
    $rows   = Import-Csv -Path $Path -Encoding UTF8
    $server = 'DC01'     # every AD call uses one DC, so we never wait for replication
    $log    = @{ LogPath = $config.LogPath; Ticket = $Ticket }

    # If the log can't be written this fails here, before any account is created
    Write-AcmeLog @log -Action 'Import started' -Target $Path -Result 'OK'

    # 2. Validate. Bad rows are already reported with a warning by Test-AcmeHireRow.
    $checked = Test-AcmeHireRow -Row $rows -Config $config

    # 3. Walk the good rows
    $created = 0; $skipped = 0; $failed = 0; $rejected = 0
    foreach ($r in $checked) {
        if (-not $r.IsValid) {
            $rejected++
            Write-AcmeLog @log -Action 'Validate' -Target $r.EmployeeID -Result "Rejected: $($r.Reason)"
            continue
        }

        $username = $null
        try {
            # Already hired? Then leave them alone, so the same CSV can be run twice
            $id = $r.EmployeeID
            if (Get-ADUser -Filter 'EmployeeID -eq $id' -Server $server -ErrorAction Stop) {
                $skipped++
                Write-AcmeLog @log -Action 'Create user' -Target $id -Result 'Skipped: EmployeeID already exists'
                continue
            }

            $username = New-AcmeUsername -FirstName $r.FirstName -LastName $r.LastName -Server $server
            if (-not $PSCmdlet.ShouldProcess("$username ($($r.Department))", 'Create user')) { $created++; continue }

            # A leftover folder could hold a former employee's files, so never reuse one
            $homePath = "$($config.HomeRoot)\$username"
            if (Test-Path $homePath) { throw "home folder $homePath already exists" }

            $department = $config.Departments[$r.Department]
            $display    = "$($r.FirstName) $($r.LastName)"
            $name       = $display
            if ($username -match '\d$') { $name = "$display ($username)" }   # two John Smiths need different names

            $new = @{
                Name                  = $name
                DisplayName           = $display
                GivenName             = $r.FirstName
                Surname               = $r.LastName
                SamAccountName        = $username
                UserPrincipalName     = "$username@$($config.Domain)"
                Path                  = "$($department.OU),$($config.UserBaseOU)"
                EmployeeID            = $id
                Title                 = $r.Title
                Department            = $r.Department
                Company               = $config.Company
                Description           = "Created $(Get-Date -Format 'yyyy-MM-dd') - $Ticket"
                AccountPassword       = $null
                ChangePasswordAtLogon = $true
                Enabled               = $true
                Server                = $server
            }

            if ($r.ManagerEmployeeID) {
                $managerId = $r.ManagerEmployeeID
                $manager   = Get-ADUser -Filter 'EmployeeID -eq $managerId' -Server $server
                if ($manager) { $new.Manager = $manager.DistinguishedName }
                else { Write-Warning "${username}: manager $managerId not found, left blank" }
            }

            $password            = New-AcmeTempPassword
            $new.AccountPassword = ConvertTo-SecureString $password -AsPlainText -Force
            $user                = New-ADUser @new -PassThru -ErrorAction Stop

            # Shown on screen only (Write-Host still shows inside Measure-Command). Never logged.
            Write-Host "$username  temporary password: $password"

            foreach ($group in $department.Groups) {
                Add-ADGroupMember -Identity $group -Members $user -Server $server -ErrorAction Stop
            }

            # Home folder. The SID works even if FS01 has not heard of the new account yet
            New-Item -ItemType Directory -Path $homePath -ErrorAction Stop | Out-Null
            $acl = icacls $homePath /grant "*$($user.SID.Value):(OI)(CI)M"
            if ($LASTEXITCODE -ne 0) { throw "icacls failed: $acl" }
            Set-ADUser -Identity $user -HomeDirectory $homePath -HomeDrive $config.HomeDrive -Server $server -ErrorAction Stop

            $created++
            Write-AcmeLog @log -Action 'Create user' -Target $username -Result 'Created'
        }
        catch {
            # One person failing must not stop the rest
            # shortcut: a half-made account is skipped on the next run, so finish it by hand or delete it and rerun
            $failed++
            $who = if ($username) { $username } else { $r.EmployeeID }
            Write-Warning "${who}: $_"
            Write-AcmeLog @log -Action 'Create user' -Target $who -Result "Failed: $_"
        }
    }

    $verb = if ($WhatIfPreference) { 'to create' } else { 'created' }
    Write-Host "Ticket $Ticket : $created $verb, $skipped skipped, $failed failed, $rejected rejected"
}
