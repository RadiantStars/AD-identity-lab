$ou = "OU=Users,OU=ACME,DC=corp,DC=acme,DC=internal"
dsacls $ou /I:S /G "ACME\GG-Role-HelpDesk:CA;Reset Password;user"
dsacls $ou /I:S /G "ACME\GG-Role-HelpDesk:RPWP;pwdLastSet;user"
dsacls $ou /I:S /G "ACME\GG-Role-HelpDesk:RPWP;lockoutTime;user"