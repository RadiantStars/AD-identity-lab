function Grant-AcmeFolderAccess {
    param(
        [Parameter(Mandatory)] [string] $Path,
        [Parameter(Mandatory)] $Sid          # a SecurityIdentifier, from the new AD user
    )

    # Writes the SID straight into the folder's permissions. icacls tries to look it up first,
    # which fails while the new account has not replicated to every domain controller.
    $folder = Get-Item -LiteralPath $Path -ErrorAction Stop
    $acl    = $folder.GetAccessControl('Access')
    $rule   = New-Object System.Security.AccessControl.FileSystemAccessRule($Sid, 'Modify', 'ContainerInherit,ObjectInherit', 'None', 'Allow')
    $acl.AddAccessRule($rule)
    $folder.SetAccessControl($acl)
}
