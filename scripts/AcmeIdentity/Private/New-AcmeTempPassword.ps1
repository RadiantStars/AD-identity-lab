function New-AcmeTempPassword {
    # Exactly 64 characters, so a random byte (0-255) picks each one equally often. No look-alikes (I, O, l, 0, 1).
    $chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#$%*?'
    $rng   = [System.Security.Cryptography.RandomNumberGenerator]::Create()   # not Get-Random, which is predictable
    $bytes = New-Object byte[] 20

    do {
        $rng.GetBytes($bytes)
        $password = -join ($bytes | ForEach-Object { $chars[$_ % 64] })
    } until ($password -cmatch '[A-Z]' -and $password -cmatch '[a-z]' -and $password -match '\d' -and $password -match '[!@#$%*?]')

    $password
}
