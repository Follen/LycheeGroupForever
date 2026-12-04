param(
    [string]$Installation = 'D:\Game\World of Warcraft\_forever_'
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$repoRoot = Split-Path -Parent $PSScriptRoot
$started = [DateTime]::UtcNow
$audit = Join-Path $repoRoot '.audit'
$evidencePath = Join-Path $audit ('verify-lgf-live-{0}.json' -f $started.ToString('yyyyMMddTHHmmss.fffffffZ'))
$evidence = [ordered]@{
    schema = 'verify-lgf-live.v1'
    startedUtc = $started.ToString('o')
    installation = $Installation
    status = 'FAILED'
    reason = 'setup'
    steps = [System.Collections.Generic.List[object]]::new()
}
$exitCode = 1
$mutex = $null
$ownsMutex = $false

function Invoke-Live([string[]]$Arguments, [switch]$AllowProbeFailure, [switch]$AllowObservationRace) {
    $command = @('live') + $Arguments
    $output = & $cli @command 2>&1
    $code = $LASTEXITCODE
    $stdout = ($output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }) -join "`n"
    $stderr = ($output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] }) -join "`n"
    $entry = [ordered]@{ arguments = $command; exitCode = $code; stderr = $stderr }
    $evidence.steps.Add($entry)
    try {
        $entry.reply = ConvertFrom-Json -InputObject $stdout
    } catch {
        $entry.stdout = $stdout
        throw 'Lychee Dev returned invalid JSON'
    }
    if ($AllowObservationRace -and $code -eq 6 -and $entry.reply.schema -eq 'lycheedev.result.v2' -and
        $null -eq $entry.reply.data -and $entry.reply.error.message -in @(
            'no unique Live v2 mailbox; check live doctor', 'Lua mailbox publication changed during observation')) {
        return
    }
    $completedFailure = $AllowProbeFailure -and $code -eq 5 -and $entry.reply.data.receipt.report.ok -eq $false
    if ($entry.reply.schema -ne 'lycheedev.result.v2' -or
        (-not $completedFailure -and ($code -ne 0 -or $entry.reply.ok -ne $true))) {
        $detail = $entry.reply.data.receipt.report.error ?? $entry.reply.error.message
        throw "Lychee Dev $($Arguments[0]) failed with exit $code. $detail"
    }
    return $entry.reply.data
}

function Read-LiveStatus([string[]]$Target) {
    for ($attempt = 1; $attempt -le 4; $attempt++) {
        $status = Invoke-Live (@('status') + $Target) -AllowObservationRace
        if ($status) { return $status }
        if ($attempt -lt 4) { Start-Sleep -Milliseconds 250 }
    }
    throw 'Live mailbox is unavailable after four read-only status checks'
}

try {
    $installationPath = (Get-Item -LiteralPath $Installation).FullName
    $evidence.installation = $installationPath
    $targetHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData(
        [Text.Encoding]::UTF8.GetBytes($installationPath.ToUpperInvariant())))
    $mutex = [Threading.Mutex]::new($false, "Local\verify-lgf-live-$targetHash")
    try {
        $ownsMutex = $mutex.WaitOne(0)
    } catch [Threading.AbandonedMutexException] {
        $ownsMutex = $true
    }
    if (-not $ownsMutex) {
        $evidence.status = 'BLOCKED'
        $evidence.reason = 'verification_in_progress'
        return
    }

    $evidence.reason = 'deploy'
    $deployment = [ordered]@{ step = 'deploy'; packages = [System.Collections.Generic.List[object]]::new() }
    $evidence.steps.Add($deployment)
    & (Join-Path $PSScriptRoot 'Deploy-Forever.ps1') -Installation $installationPath | ForEach-Object {
        $deployment.packages.Add($_)
    }

    $evidence.reason = 'doctor'
    $cli = (Get-Command lycheedev).Source
    $evidence.lycheedev = & $cli --version
    $evidence.revision = & git -C $repoRoot rev-parse HEAD
    $report = Invoke-Live @('doctor', '--installation', $installationPath, '--probe-processes')
    if ($null -eq $report.inventory.windows) { throw 'Doctor did not return an inventory of client windows' }
    $windows = @($report.inventory.windows | Where-Object { $_.installation.TrimEnd('\', '/') -eq $installationPath })
    if ($windows.Count -eq 0) {
        $evidence.status = 'BLOCKED'
        $evidence.reason = 'start_client'
        $exitCode = 0
        return
    }
    if ($windows.Count -ne 1) {
        $evidence.status = 'BLOCKED'
        $evidence.reason = 'multiple_forever_windows'
        return
    }
    $evidence.window = $windows[0]
    $blockers = @($report.checks | Where-Object { $_.severity -eq 'blocker' })
    if ($blockers.Count -gt 0) {
        $evidence.status = 'BLOCKED'
        $evidence.reason = $blockers[0].action_code
        $evidence.detail = $blockers[0].detail
        return
    }

    $target = @('--installation', $installationPath, '--pid', [string]$windows[0].pid)
    $evidence.reason = 'client_status'
    $before = Read-LiveStatus $target
    if ($before.state.product -ne 'forever' -or $before.state.running -or $before.state.inCombat) {
        throw 'Expected a ready Forever mailbox outside combat with no active transaction'
    }

    $evidence.reason = 'reload'
    $reload = Invoke-Live (@('reload', '--timeout-ms', '30000') + $target)
    if ($reload.state -ne 'done' -or $reload.cleanup_error -or $reload.resources_released -eq $false) {
        throw 'Managed reload did not complete with clean teardown. Preserve the ticket for live recover.'
    }
    $after = Read-LiveStatus $target
    if ($after.state.product -ne 'forever' -or -not $after.state.runtime -or
        $after.state.runtime -eq $before.state.runtime -or $after.state.running -or $after.state.reloadRequired -or
        $after.state.inCombat) {
        throw 'Managed reload did not produce a fresh, ready Forever runtime'
    }

    $peak = 0
    $failed = [System.Collections.Generic.List[object]]::new()
    $evidence.failedProbes = $failed
    foreach ($name in @('probe_cold_login', 'probe_e2e_features', 'probe_perf_gates')) {
        $evidence.reason = $name
        if ($name -eq 'probe_perf_gates') { Start-Sleep -Seconds 1 }
        $ready = Read-LiveStatus $target
        if ($ready.state.runtime -ne $after.state.runtime -or $ready.state.running -or
            $ready.state.reloadRequired -or $ready.state.inCombat) {
            throw 'Probe requires the same ready runtime as the cold-login check'
        }
        $relativePath = "tests/live/$name.lua"
        $file = Join-Path $repoRoot $relativePath
        $arguments = @('exec', '--no-daemon', '--file', $file, '--budget', '30', '--timeout-ms', '45000') + $target
        for ($attempt = 1; $attempt -le 4; $attempt++) {
            $transaction = Invoke-Live $arguments -AllowProbeFailure -AllowObservationRace
            if ($transaction) { break }
            if ($attempt -eq 4) { throw 'Live mailbox repeatedly changed before probe submission' }
            Start-Sleep -Milliseconds 250
            $observed = Read-LiveStatus $target
            if ($observed.state.runtime -ne $ready.state.runtime -or $observed.state.nextSlot -ne $ready.state.nextSlot -or
                $observed.state.owner -ne $ready.state.owner -or $observed.state.fence -ne $ready.state.fence -or
                $observed.state.running -or $observed.state.reloadRequired -or $observed.state.inCombat) {
                throw 'Live state changed during submission. Inspect the original operation before retrying.'
            }
        }
        $receipt = $transaction.receipt
        $probeReport = $receipt.report
        if ($transaction.state -ne 'done' -or $transaction.cleanup_error -or $transaction.resources_released -eq $false -or
            $receipt.head.state -ne 'reported' -or $receipt.head.runtime -ne $after.state.runtime -or
            $probeReport.resourcesReleased -ne $true) {
            throw "Probe failed or its receipt is incomplete. $($probeReport.error)"
        }
        if ($probeReport.ok -ne $true) {
            if ($name -eq 'probe_cold_login') { throw $probeReport.error }
            $failed.Add([ordered]@{ probe = $name; error = $probeReport.error })
            continue
        }
        if ($probeReport.result.probe -ne $name) { throw 'Probe result has an unexpected identity' }
        $bytes = $probeReport.result.peakMemoryBytes
        if ($bytes -isnot [ValueType] -or $bytes -le 0 -or $bytes -gt 20000000) {
            throw "Probe supplied an invalid or over-budget memory peak ($bytes bytes)"
        }
        $peak = [Math]::Max($peak, [double]$bytes)
    }

    if ($failed.Count -gt 0) {
        $evidence.reason = $failed[0].probe
        $evidence.detail = ($failed | ForEach-Object { "$($_.probe): $($_.error)" }) -join ' | '
        return
    }
    $evidence.peakMemoryBytes = $peak
    $evidence.status = 'PASSED'
    $evidence.reason = 'all_probes_complete'
    $exitCode = 0
} catch {
    $evidence.detail = $_.Exception.Message
} finally {
    if ($ownsMutex) { $mutex.ReleaseMutex() }
    if ($mutex) { $mutex.Dispose() }
    $evidence.finishedUtc = [DateTime]::UtcNow.ToString('o')
    New-Item -ItemType Directory -Path $audit -Force | Out-Null
    $evidence | ConvertTo-Json -Depth 64 | Set-Content -LiteralPath $evidencePath -Encoding utf8
    $saved = Get-Content -Raw -LiteralPath $evidencePath | ConvertFrom-Json
    if ($saved.schema -ne $evidence.schema -or [DateTimeOffset]$saved.startedUtc -ne [DateTimeOffset]$evidence.startedUtc -or
        $saved.status -ne $evidence.status -or $saved.steps.Count -ne $evidence.steps.Count) {
        throw "Could not verify retained evidence at $evidencePath"
    }
    $summary = [ordered]@{
        status = $evidence.status
        summary = "$($evidence.status): $($evidence.reason)"
        evidence = $evidencePath
    }
    if ($evidence.detail) { $summary.detail = $evidence.detail }
    if ($evidence.peakMemoryBytes) { $summary.peakMemoryBytes = $evidence.peakMemoryBytes }
    $summary | ConvertTo-Json -Compress | Write-Output
    exit $exitCode
}
