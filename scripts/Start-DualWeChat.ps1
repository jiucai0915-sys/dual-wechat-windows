#Requires -Version 5.1

[CmdletBinding()]
param(
    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$SecondaryUser = 'WeChat2',

    [Parameter()]
    [string]$WeChatPath,

    [Parameter()]
    [switch]$SkipPrimary,

    [Parameter()]
    [switch]$InspectOnly,

    [Parameter()]
    [ValidateRange(0, 120)]
    [int]$VerifyWaitSeconds = 20
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Add-ExecutableCandidate {
    param(
        [Parameter(Mandatory = $true)]
        [System.Collections.Generic.List[string]]$Candidates,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Path
    )

    if ([string]::IsNullOrWhiteSpace($Path)) {
        return
    }

    $cleanPath = $Path.Trim().Trim('"') -replace ',\d+$', ''
    if (Test-Path -LiteralPath $cleanPath -PathType Leaf) {
        $resolvedPath = (Resolve-Path -LiteralPath $cleanPath).Path
        if (-not $Candidates.Contains($resolvedPath)) {
            [void]$Candidates.Add($resolvedPath)
        }
    }
}

function Resolve-WeChatExecutable {
    param(
        [Parameter()]
        [string]$ExplicitPath
    )

    $candidates = [System.Collections.Generic.List[string]]::new()

    if (-not [string]::IsNullOrWhiteSpace($ExplicitPath)) {
        Add-ExecutableCandidate -Candidates $candidates -Path $ExplicitPath
        if ($candidates.Count -eq 0) {
            throw "WeChatPath does not point to an existing file: $ExplicitPath"
        }
        return $candidates[0]
    }

    $programRoots = @($env:ProgramFiles, ${env:ProgramFiles(x86)}) |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
        Select-Object -Unique

    $relativePaths = @(
        'Tencent\Weixin\Weixin.exe',
        'Tencent\WeChat\WeChat.exe',
        'Weixin\Weixin.exe',
        'WeChat\WeChat.exe'
    )

    foreach ($root in $programRoots) {
        foreach ($relativePath in $relativePaths) {
            Add-ExecutableCandidate -Candidates $candidates -Path (Join-Path $root $relativePath)
        }
    }

    $registryPaths = @(
        'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )

    foreach ($registryPath in $registryPaths) {
        $entries = Get-ItemProperty -Path $registryPath -ErrorAction SilentlyContinue

        foreach ($entry in $entries) {
            $displayNameProperty = $entry.PSObject.Properties['DisplayName']
            $displayName = if ($null -ne $displayNameProperty) { [string]$displayNameProperty.Value } else { '' }
            $publisherProperty = $entry.PSObject.Properties['Publisher']
            $publisher = if ($null -ne $publisherProperty) { [string]$publisherProperty.Value } else { '' }
            if ($displayName -notmatch 'Weixin|WeChat' -and $publisher -notmatch 'Tencent') {
                continue
            }

            $displayIconProperty = $entry.PSObject.Properties['DisplayIcon']
            if ($null -ne $displayIconProperty) {
                Add-ExecutableCandidate -Candidates $candidates -Path ([string]$displayIconProperty.Value)
            }

            $installLocationProperty = $entry.PSObject.Properties['InstallLocation']
            $installLocation = if ($null -ne $installLocationProperty) { [string]$installLocationProperty.Value } else { '' }
            if (-not [string]::IsNullOrWhiteSpace($installLocation)) {
                Add-ExecutableCandidate -Candidates $candidates -Path (Join-Path $installLocation 'Weixin.exe')
                Add-ExecutableCandidate -Candidates $candidates -Path (Join-Path $installLocation 'WeChat.exe')
            }
        }
    }

    foreach ($commandName in @('Weixin.exe', 'WeChat.exe')) {
        $command = Get-Command -Name $commandName -CommandType Application -ErrorAction SilentlyContinue |
            Select-Object -First 1
        if ($null -ne $command) {
            Add-ExecutableCandidate -Candidates $candidates -Path $command.Source
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
        foreach ($relativePath in $relativePaths) {
            Add-ExecutableCandidate -Candidates $candidates -Path (Join-Path $env:LOCALAPPDATA $relativePath)
        }
    }

    if ($candidates.Count -eq 0) {
        throw 'No WeChat desktop executable was found. Install the official desktop client for all users, or pass the signed executable with -WeChatPath.'
    }

    return $candidates[0]
}

function Get-InstallScope {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ExecutablePath
    )

    $programRoots = @($env:ProgramFiles, ${env:ProgramFiles(x86)}) |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) }

    foreach ($root in $programRoots) {
        $normalizedRoot = [IO.Path]::GetFullPath($root).TrimEnd('\') + '\'
        if ($ExecutablePath.StartsWith($normalizedRoot, [StringComparison]::OrdinalIgnoreCase)) {
            return 'Machine'
        }
    }

    $profileRoot = [IO.Path]::GetFullPath($env:USERPROFILE).TrimEnd('\') + '\'
    if ($ExecutablePath.StartsWith($profileRoot, [StringComparison]::OrdinalIgnoreCase)) {
        return 'CurrentUser'
    }

    return 'Unknown'
}

if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
    throw 'This script must run on Windows.'
}

$resolvedWeChatPath = Resolve-WeChatExecutable -ExplicitPath $WeChatPath
$signature = Get-AuthenticodeSignature -FilePath $resolvedWeChatPath
$installScope = Get-InstallScope -ExecutablePath $resolvedWeChatPath
$signerSubject = if ($null -ne $signature.SignerCertificate) { $signature.SignerCertificate.Subject } else { $null }

$inspection = [PSCustomObject]@{
    WeChatPath       = $resolvedWeChatPath
    FileName         = [IO.Path]::GetFileName($resolvedWeChatPath)
    SignatureStatus  = [string]$signature.Status
    SignerSubject    = $signerSubject
    InstallScope     = $installScope
    CurrentUser      = "$env:USERDOMAIN\$env:USERNAME"
    SecondaryUser    = $SecondaryUser
}

$inspection

if ($signature.Status -ne [System.Management.Automation.SignatureStatus]::Valid) {
    throw "The WeChat executable does not have a valid Authenticode signature (status: $($signature.Status)). Reinstall it from the official source."
}

if ([string]::IsNullOrWhiteSpace($signerSubject) -or $signerSubject -notmatch 'Tencent') {
    throw "The executable has a valid signature, but its signer is not recognized as Tencent: '$signerSubject'. Stop and obtain the official WeChat desktop client."
}

if ($installScope -eq 'CurrentUser') {
    throw 'The detected WeChat executable is installed inside the current Windows user profile. Install the official desktop client for all users under Program Files; this script will not weaken profile permissions.'
}

if ($InspectOnly) {
    return
}

if ($installScope -ne 'Machine') {
    throw "The WeChat installation scope is '$installScope', not a verified machine-wide Program Files installation. Pass the correct signed Program Files executable with -WeChatPath."
}

$isElevated = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator
)
if ($isElevated) {
    throw 'Run this launcher from a normal, non-elevated PowerShell window so both WeChat windows use ordinary desktop-user tokens.'
}

$workingDirectory = Split-Path -Parent $resolvedWeChatPath

$qualifiedSecondaryUser = $SecondaryUser
if ($SecondaryUser -notmatch '[\\@]') {
    $qualifiedSecondaryUser = "$env:COMPUTERNAME\$SecondaryUser"

    if (Get-Command -Name Get-LocalUser -ErrorAction SilentlyContinue) {
        $localUser = Get-LocalUser -Name $SecondaryUser -ErrorAction SilentlyContinue
        if ($null -eq $localUser) {
            throw "Local user '$SecondaryUser' does not exist. Run New-WeChatSecondaryUser.ps1 once from an elevated PowerShell window."
        }
        if (-not $localUser.Enabled) {
            throw "Local user '$SecondaryUser' is disabled. Enable it explicitly before using this workflow."
        }
    }
}

Write-Host "Requesting Windows credentials for $qualifiedSecondaryUser."
Write-Host 'The password is handled by Get-Credential and is not written to disk or shown on the command line.'
$credential = Get-Credential -UserName $qualifiedSecondaryUser -Message 'Enter the secondary Windows account password to launch the isolated WeChat profile.'
if ($null -eq $credential) {
    throw 'Credential entry was cancelled.'
}

if (-not $SkipPrimary) {
    Write-Host "Starting the primary WeChat client as $env:USERDOMAIN\$env:USERNAME ..."
    Start-Process -FilePath $resolvedWeChatPath -WorkingDirectory $workingDirectory
}

Write-Host "Starting the secondary WeChat client as $qualifiedSecondaryUser ..."
$secondaryProcess = Start-Process -FilePath $resolvedWeChatPath -WorkingDirectory $workingDirectory -Credential $credential -LoadUserProfile -PassThru
Write-Host "Credentialed start returned process ID $($secondaryProcess.Id)."

if ($VerifyWaitSeconds -gt 0) {
    $verificationScript = Join-Path $PSScriptRoot 'Test-DualWeChat.ps1'
    try {
        & $verificationScript -WaitSeconds $VerifyWaitSeconds -RequireDistinctOwners
    }
    catch {
        Write-Warning "Automatic owner verification did not complete successfully: $($_.Exception.Message)"
        Write-Warning 'Check that two login windows are visible, then rerun Test-DualWeChat.ps1 from an elevated diagnostic shell if process-owner access is restricted.'
        throw
    }
}
