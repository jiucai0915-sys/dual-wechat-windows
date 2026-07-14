#Requires -Version 5.1
#Requires -RunAsAdministrator

[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
param(
    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$UserName = 'WeChat2',

    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$Description = 'Standard local account for an isolated second WeChat profile'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
    throw 'This script must run on Windows.'
}

if ($UserName.Length -gt 20 -or $UserName -match '["/\\\[\]:;|=,+*?<>@]') {
    throw 'UserName must be 20 characters or fewer and cannot contain Windows account-name reserved characters.'
}

$requiredCommands = @('Get-LocalUser', 'New-LocalUser', 'Get-LocalGroup', 'Get-LocalGroupMember', 'Add-LocalGroupMember')
foreach ($commandName in $requiredCommands) {
    if (-not (Get-Command -Name $commandName -ErrorAction SilentlyContinue)) {
        throw "Required command '$commandName' is unavailable. On 64-bit Windows, run 64-bit Windows PowerShell or PowerShell 7 as Administrator."
    }
}

$existingUser = Get-LocalUser -Name $UserName -ErrorAction SilentlyContinue
if ($null -ne $existingUser) {
    Write-Host "Local user '$UserName' already exists. No account or password changes were made."
}
else {
    Write-Host "Creating standard local user '$UserName'."
    if (-not $PSCmdlet.ShouldProcess("$env:COMPUTERNAME\$UserName", 'Create standard local user')) {
        return
    }

    Write-Host 'Enter a strong Windows password. It is read as a SecureString and is not saved by this script.'
    $password = Read-Host -Prompt "Password for $env:COMPUTERNAME\$UserName" -AsSecureString

    if ($null -eq $password -or $password.Length -eq 0) {
        throw 'A non-empty password is required.'
    }

    $existingUser = New-LocalUser -Name $UserName -Password $password -Description $Description -UserMayNotChangePassword:$false
}

if (-not $existingUser.Enabled) {
    throw "Local user '$UserName' is disabled. This script will not enable an existing account automatically."
}

$administratorsGroup = Get-LocalGroup -SID 'S-1-5-32-544'
$isAdministrator = Get-LocalGroupMember -Group $administratorsGroup.Name -ErrorAction SilentlyContinue |
    Where-Object { $_.SID.Value -eq $existingUser.SID.Value }

if ($isAdministrator) {
    throw "Safety check failed: '$UserName' is a member of the Administrators group. Remove that membership before using the account for WeChat."
}

$usersGroup = Get-LocalGroup -SID 'S-1-5-32-545'
$isMember = Get-LocalGroupMember -Group $usersGroup.Name -ErrorAction SilentlyContinue |
    Where-Object { $_.SID.Value -eq $existingUser.SID.Value }

if (-not $isMember) {
    if ($PSCmdlet.ShouldProcess("$env:COMPUTERNAME\$UserName", "Add to standard group '$($usersGroup.Name)'")) {
        Add-LocalGroupMember -Group $usersGroup.Name -Member $existingUser
    }
}

Write-Host "Created standard local user '$env:COMPUTERNAME\$UserName'."
Write-Host 'No password was written to disk. Run Start-DualWeChat.ps1 later from a normal, non-elevated PowerShell window.'
return (Get-LocalUser -Name $UserName)
