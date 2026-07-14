#Requires -Version 5.1

[CmdletBinding()]
param(
    [Parameter()]
    [ValidateRange(0, 120)]
    [int]$WaitSeconds = 0,

    [Parameter()]
    [switch]$RequireDistinctOwners
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
    throw 'This script must run on Windows.'
}

function Get-WeChatProcessOwners {
    $processes = Get-CimInstance -ClassName Win32_Process -Filter "Name='Weixin.exe' OR Name='WeChat.exe'" -ErrorAction Stop
    $rows = @(
        foreach ($process in $processes) {
            $ownerName = $null
            $ownerStatus = 'Unavailable'

            try {
                $owner = Invoke-CimMethod -InputObject $process -MethodName GetOwner -ErrorAction Stop
                if ($owner.ReturnValue -eq 0) {
                    $ownerName = if ([string]::IsNullOrWhiteSpace($owner.Domain)) {
                        $owner.User
                    }
                    else {
                        "$($owner.Domain)\$($owner.User)"
                    }
                    $ownerStatus = 'Resolved'
                }
                else {
                    $ownerStatus = "CIM return code $($owner.ReturnValue)"
                }
            }
            catch {
                $ownerStatus = $_.Exception.Message
            }

            [PSCustomObject]@{
                Name            = $process.Name
                ProcessId       = $process.ProcessId
                Owner           = $ownerName
                OwnerStatus     = $ownerStatus
                ExecutablePath  = $process.ExecutablePath
                CreationDate    = $process.CreationDate
            }
        }
    )

    return $rows
}

$deadline = (Get-Date).AddSeconds($WaitSeconds)
do {
    $processRows = @(Get-WeChatProcessOwners)
    $owners = @($processRows |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_.Owner) } |
        Select-Object -ExpandProperty Owner -Unique)

    if ($owners.Count -ge 2 -or (Get-Date) -ge $deadline) {
        break
    }

    Start-Sleep -Seconds 1
} while ($true)

$result = [PSCustomObject]@{
    VerifiedDistinctOwners = ($owners.Count -ge 2)
    DistinctOwnerCount     = $owners.Count
    DistinctOwners         = $owners
    ProcessCount           = $processRows.Count
    Processes              = $processRows
}

$result

if ($RequireDistinctOwners -and -not $result.VerifiedDistinctOwners) {
    $unavailableCount = @($processRows | Where-Object { $_.OwnerStatus -ne 'Resolved' }).Count
    throw "Dual-instance isolation was not verified. Found $($processRows.Count) matching process(es), $($owners.Count) distinct resolved owner(s), and $unavailableCount process(es) with unavailable owner data."
}
