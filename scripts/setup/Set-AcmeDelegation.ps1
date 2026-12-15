$ou = "OU=Users,OU=ACME,DC=corp,DC=acme,DC=internal"
dsacls $ou /I:S /G "ACME\GG-Role-HelpDesk:CA;Reset Password;user"
dsacls $ou /I:S /G "ACME\GG-Role-HelpDesk:RPWP;pwdLastSet;user"
dsacls $ou /I:S /G "ACME\GG-Role-HelpDesk:RPWP;lockoutTime;user"

# Identity admins: same rights the Delegation of Control wizard granted in Phase 4 (D28)
foreach ($userOu in $ou, "OU=Users,OU=Disabled,OU=ACME,DC=corp,DC=acme,DC=internal") {
    dsacls $userOu /I:T /G "ACME\GG-Role-IdentityAdmins:CCDC;user"      # create and delete users
    dsacls $userOu /I:S /G "ACME\GG-Role-IdentityAdmins:GA;;user"       # manage users
}
dsacls "OU=Roles,OU=Groups,OU=ACME,DC=corp,DC=acme,DC=internal" /I:S /G "ACME\GG-Role-IdentityAdmins:RPWP;member;group"
