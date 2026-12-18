@{
    Domain      = 'corp.acme.internal'
    Company     = 'Acme Corp'
    UserBaseOU  = 'OU=Users,OU=ACME,DC=corp,DC=acme,DC=internal'
    DisabledOU  = 'OU=Users,OU=Disabled,OU=ACME,DC=corp,DC=acme,DC=internal'
    HomeRoot    = '\\FS01\Home$'
    HomeDrive   = 'H:'
    LogPath     = '\\FS01\ITLogs$\AcmeIdentity'
    Departments = @{
        Engineering = @{ OU = 'OU=Engineering'; Groups = @('GG-Dept-Engineering') }
        Finance     = @{ OU = 'OU=Finance';     Groups = @('GG-Dept-Finance') }
        HR          = @{ OU = 'OU=HR';          Groups = @('GG-Dept-HR') }
        IT          = @{ OU = 'OU=IT';          Groups = @('GG-Dept-IT') }
        Sales       = @{ OU = 'OU=Sales';       Groups = @('GG-Dept-Sales') }
    }
}
