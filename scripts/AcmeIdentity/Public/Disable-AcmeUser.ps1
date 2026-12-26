function Disable-AcmeUser {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)] [string] $Identity,   # username, e.g. amartinez
        [Parameter(Mandatory)] [string] $Ticket      # e.g. INC-1042
    )

    $config = Import-PowerShellDataFile (Join-Path $PSScriptRoot '..\config\AcmeConfig.psd1')
    $server = 'DC01'
    $log    = @{ LogPath = $config.LogPath; Ticket = $Ticket }

    $user = Get-ADUser -Identity $Identity -Properties MemberOf -Server $server -ErrorAction Stop

    # Only ordinary staff. This also stops it being pointed at an admin account by mistake
    if ($user.DistinguishedName -notlike "*,$($config.UserBaseOU)") {
        throw "$Identity is not in $($config.UserBaseOU). Already disabled, or not an ordinary user."
    }

    if (-not $PSCmdlet.ShouldProcess($Identity, 'Disable, remove groups and move')) { return }

    try {
        # 1. Record the groups first, so a mistake or a rehire can be undone
        $folder = "$($config.LogPath)\leavers"
        if (-not (Test-Path $folder)) { New-Item -ItemType Directory -Path $folder -ErrorAction Stop | Out-Null }
        $record = "$folder\$Identity-$(Get-Date -Format 'yyyyMMdd-HHmmss').json"
        [pscustomobject]@{ User = $Identity; Ticket = $Ticket; OldDN = $user.DistinguishedName; Groups = @($user.MemberOf) } |
            ConvertTo-Json | Set-Content -Path $record -Encoding UTF8 -ErrorAction Stop
        Write-AcmeLog @log -Action 'Save groups' -Target $Identity -Result $record

        # 2. Cut off access: disable, then a random password nobody knows
        Disable-ADAccount -Identity $user -Server $server -ErrorAction Stop
        $password = ConvertTo-SecureString (New-AcmeTempPassword) -AsPlainText -Force
        Set-ADAccountPassword -Identity $user -Reset -NewPassword $password -Server $server -ErrorAction Stop
        Write-AcmeLog @log -Action 'Disable and reset password' -Target $Identity -Result 'OK'

        # 3. Remove groups. MemberOf never lists Domain Users, so that one stays
        foreach ($group in $user.MemberOf) {
            try {
                Remove-ADGroupMember -Identity $group -Members $user -Server $server -Confirm:$false -ErrorAction Stop
                Write-AcmeLog @log -Action 'Remove group' -Target $Identity -Result $group
            }
            catch {
                # Usually a group outside the delegated rights. Report it; never work around it with Domain Admin
                Write-Warning "${Identity}: needs escalation, could not remove $group"
                Write-AcmeLog @log -Action 'Remove group' -Target $Identity -Result "NEEDS ESCALATION: $group : $_"
            }
        }

        # 4. Label, then move last (moving changes the account's DN)
        $note = "Disabled $(Get-Date -Format 'yyyy-MM-dd') by $env:USERNAME - $Ticket"
        Set-ADUser -Identity $user -Description $note -Server $server -ErrorAction Stop
        Move-ADObject -Identity $user.DistinguishedName -TargetPath $config.DisabledOU -Server $server -ErrorAction Stop
        Write-AcmeLog @log -Action 'Move to Disabled OU' -Target $Identity -Result 'OK'

        Write-Host "Ticket $Ticket : $Identity disabled and moved. Sign out any session they still have open."
    }
    catch {
        Write-AcmeLog @log -Action 'Disable user' -Target $Identity -Result "Failed: $_"
        throw
    }
}
