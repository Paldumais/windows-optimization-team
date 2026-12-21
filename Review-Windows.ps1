#Requires -Version 5.1
# A local decision journal. No user-provided command, script, path or free-form note.
[CmdletBinding(DefaultParameterSetName='Review', PositionalBinding=$false)]
param(
    [Parameter(ParameterSetName='Review')]
    [ValidateSet('Overall','Startup','Responsiveness','Battery','Display','Stability')]
    [string]$Focus = 'Overall',
    [Parameter(ParameterSetName='Review')]
    [ValidateSet('Unknown','Idle','Active')][string]$Workload = 'Unknown',
    [Parameter(ParameterSetName='Review')]
    [ValidateSet('Unknown','Efficiency','Balanced','Performance')][string]$PowerMode = 'Unknown',
    [Parameter(ParameterSetName='Review')][switch]$Refresh,

    [Parameter(ParameterSetName='History',Mandatory=$true)][switch]$History,

    [Parameter(ParameterSetName='History')]
    [Parameter(ParameterSetName='Decide',Mandatory=$true)]
    [Parameter(ParameterSetName='Report',Mandatory=$true)]
    [ValidatePattern('^[a-f0-9]{12}$')][string]$Id,
    [Parameter(ParameterSetName='Decide',Mandatory=$true)]
    [ValidateSet('Proceed','NeedEvidence','Pause')][string]$Verdict,
    [Parameter(ParameterSetName='Decide',Mandatory=$true)]
    [ValidateSet('Keep','Measure','Pause','StartupApp','BalancedOnBattery','Display60Hz')]
    [string]$Decision,
    [Parameter(ParameterSetName='Decide',Mandatory=$true)]
    [ValidateSet('NoIssue','CPU','Memory','DiskSpace','StartupImpact','PowerMode','RefreshRate',
        'Storage','SystemEvents','UserReport','Incomplete','PriorTrial','Tradeoff')]
    [string]$Finding,

    [Parameter(ParameterSetName='Report',Mandatory=$true)]
    [ValidateSet('Improved','NoBenefit','Worse','Skipped','Reverted')][string]$Outcome,
    [Parameter(ParameterSetName='Report')]
    [ValidateSet('Seconds','PercentPointsPerHour','Watts')][string]$Metric,
    [Parameter(ParameterSetName='Report')][ValidateRange(0,100000)][decimal]$Before,
    [Parameter(ParameterSetName='Report')][ValidateRange(0,100000)][decimal]$After
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
if ($env:OS -ne 'Windows_NT') { throw 'Use a local Windows session on the intended PC.' }
if ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT) {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Use a standard, non-elevated PowerShell session.'
    }
}
$mode = $PSCmdlet.ParameterSetName
$trialNames = @('StartupApp','BalancedOnBattery','Display60Hz')
$folder = [IO.Path]::Combine($PSScriptRoot,'.windows-team')
$journal = [IO.Path]::Combine($folder,'reviews.json')
$lockFile = [IO.Path]::Combine($folder,'review.lock')
$collector = [IO.Path]::Combine($PSScriptRoot,'Check-Windows.ps1')
$expectedHash = '76a7682726af9f002101b41fa47224ee1016952cb6768257bb2f61504967a042'
$now = [datetime]::UtcNow
$stamp = $now.ToString('yyyy-MM-dd HH:mm:ss',[cultureinfo]::InvariantCulture)

function Assert-LocalPath([string]$Path) {
    try { $attributes = [IO.File]::GetAttributes($Path) }
    catch [IO.FileNotFoundException] { return }
    catch [IO.DirectoryNotFoundException] { return }
    if ($attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw 'A linked review path was detected. Stop and use a trusted local project folder.'
    }
}

function Read-Journal {
    if (-not [IO.File]::Exists($journal)) {
        return [pscustomobject]@{ Version=1; Records=@() }
    }
    # Only expose fixed categories. Parser and filesystem errors can include private data.
    $reason = 'Read error'
    try {
        if ([IO.FileInfo]::new($journal).Length -gt 524288) { throw 'Too large' }
        $raw = [IO.File]::ReadAllText($journal)
        $reason = 'Parse error'
        $state = ConvertFrom-Json -InputObject $raw
        $reason = 'Invalid record'
        if ($state.Version -ne 1 -or $state.Records -isnot [array] -or
            $state.Records.Count -gt 33) { throw 'Invalid format' }
        $seen = @{}
        $tried = @{}
        $open = 0
        foreach ($row in $state.Records) {
            if ($row.Id -notmatch '^[a-f0-9]{12}$' -or $seen.ContainsKey($row.Id) -or
                $row.Focus -notin @('Overall','Startup','Responsiveness','Battery','Display','Stability') -or
                $row.Decision -notin ($trialNames + @('Pending','Pause','Measure','Keep')) -or
                $row.Context -isnot [pscustomobject] -or -not $row.Context.Windows -or
                $row.Outcome -notin @('Open','Improved','NoBenefit','Worse','Skipped','Reverted','None')) {
                throw 'Invalid record'
            }
            if ($row.Workload -notin @('Unknown','Idle','Active') -or
                $row.PowerMode -notin @('Unknown','Efficiency','Balanced','Performance') -or
                $row.Safety -ne (Get-Safety $row.Context) -or
                $row.Verdict -notin @($null,'Proceed','NeedEvidence','Pause') -or
                $row.Finding -notin @($null,'NoIssue','CPU','Memory','DiskSpace','StartupImpact',
                    'PowerMode','RefreshRate','Storage','SystemEvents','UserReport','Incomplete','PriorTrial','Tradeoff') -or
                ($row.Safety -in @('Storage','SystemEvents') -and $row.Decision -ne 'Pause') -or
                ($row.Safety -eq 'Incomplete' -and $row.Decision -ne 'Measure')) {
                throw 'Invalid safety data'
            }
            if ($row.Decision -in $trialNames) {
                if ($tried.ContainsKey($row.Decision) -or $row.Outcome -eq 'None' -or
                    $row.Verdict -ne 'Proceed' -or $row.Safety -ne 'Review') { throw 'Invalid trial' }
                $tried[$row.Decision] = $true
                if ($row.Outcome -eq 'Open') { $open++ }
                if ($open -gt 1) { throw 'Overlapping trials' }
            } elseif ($row.Outcome -ne 'None') { throw 'Unexpected outcome' }
            $seen[$row.Id] = $true
            [void][datetime]::ParseExact($row.Utc,'yyyy-MM-dd HH:mm:ss',[cultureinfo]::InvariantCulture)
        }
        return $state
    } catch {
        $categories = @('Too large','Invalid format','Invalid record','Invalid safety data',
                        'Invalid trial','Overlapping trials','Unexpected outcome')
        if ($_.Exception.Message -cin $categories) { $reason = $_.Exception.Message }
        throw "Cannot validate local history ($reason). The original file was left intact. Review it privately before continuing."
    }
}

function Save-Journal($State) {
    # Write a complete replacement beside the original, with the exclusive lock held.
    $temp = [IO.Path]::Combine($folder,([guid]::NewGuid().ToString('N') + '.tmp'))
    $json = ConvertTo-Json -InputObject $State -Depth 12
    $bytes = [Text.Encoding]::UTF8.GetBytes($json)
    if ($bytes.Length -gt 524288) { throw 'History is too large. Original preserved.' }
    # Start cleanup only after CreateNew succeeds. Never remove a pre-existing file.
    $published = $false
    $stream = [IO.File]::Open($temp,'CreateNew','Write','None')
    try {
        $stream.Write($bytes,0,$bytes.Length)
        $stream.Flush($true)
        $stream.Dispose()
        $stream = $null
        if ([IO.File]::Exists($journal)) {
            [IO.File]::Replace($temp,$journal,[NullString]::Value)
        } else { [IO.File]::Move($temp,$journal) }
        $published = $true
    } finally {
        # Best effort only. A cleanup failure must not hide the original save error.
        if ($null -ne $stream) { try { $stream.Dispose() } catch {} }
        if (-not $published) { try { [IO.File]::Delete($temp) } catch {} }
    }
}

function Get-Safety($Context) {
    $events = $Context.SystemEvents7Days
    $health = $Context.DiskHealth
    if ($health -match '(?i)warning|unhealthy|failure' -or $events.Storage -gt 0) { return 'Storage' }
    if ($events.BugCheck -gt 0 -or $events.Hardware -gt 0 -or
        $events.UncleanShutdown -gt 1) { return 'SystemEvents' }
    foreach ($name in 'Storage','Hardware','BugCheck','UncleanShutdown') {
        if ($events.$name -isnot [int] -and $events.$name -isnot [long]) { return 'Incomplete' }
        if ($events.$name -lt 0) { return 'Incomplete' }
    }
    if ($health -notmatch '^Healthy(, Healthy)*$' -or $events.UncleanShutdown -gt 0 -or
        $Context.Windows -in @('Unavailable','Access denied') -or
        $Context.Model -in @('Unavailable','Access denied')) { return 'Incomplete' }
    return 'Review'
}

function Test-Recent($Row) {
    if (-not $Row) { return $false }
    $start = [datetime]::ParseExact($Row.Utc,'yyyy-MM-dd HH:mm:ss',[cultureinfo]::InvariantCulture)
    $minutes = ($now - $start).TotalMinutes
    return ($minutes -ge 0 -and $minutes -lt 60)
}

function Read-Summary([ValidateSet('Context','Measurements')][string]$Section) {
    Assert-LocalPath $collector
    if ((Get-FileHash -LiteralPath $collector -Algorithm SHA256).Hash -ne $expectedHash) {
        throw 'The diagnostic script differs from this release. Restore both scripts from the same trusted version.'
    }
    $result = & $collector -Section $Section | ConvertFrom-Json
    if (-not $result) { throw 'No diagnostic result. Check the Windows session.' }
    return $result
}

function Test-SameContext($Left,$Right) {
    return ((ConvertTo-Json $Left -Compress -Depth 5) -ceq (ConvertTo-Json $Right -Compress -Depth 5))
}

function Show-Result($Status,$Row,$Records) {
    $trials = @($Records | Where-Object { $_.Decision -in $trialNames } |
        Select-Object Id,Utc,Focus,Decision,Outcome,Measurement,OutcomeUtc)
    [ordered]@{ Status=$Status; Review=$Row; PriorTrials=$trials } | ConvertTo-Json -Depth 10
}

Assert-LocalPath $PSScriptRoot
Assert-LocalPath $folder
if ($mode -eq 'History' -and -not [IO.Directory]::Exists($folder)) {
    '{"Version":1,"Records":[]}'
    return
}
[void][IO.Directory]::CreateDirectory($folder)
Assert-LocalPath $folder
Assert-LocalPath $lockFile
try { $lock = [IO.File]::Open($lockFile,'OpenOrCreate','ReadWrite','None') }
catch { throw 'The review folder is locked or inaccessible. Do not elevate. Retry after the other review finishes.' }
try {
    Assert-LocalPath $journal
    $state = Read-Journal
    if ($mode -eq 'History') {
        if ($Id) {
            $selected = $state.Records | Where-Object { $_.Id -eq $Id }
            if (-not $selected) { throw 'No matching saved review.' }
            Show-Result 'History' $selected $state.Records
        } else {
            $rows = @($state.Records | Select-Object Id,Utc,Focus,Workload,PowerMode,Decision,
                Verdict,Finding,Outcome,Measurement,OutcomeUtc)
            [ordered]@{ Version=1; Records=$rows } | ConvertTo-Json -Depth 5
        }
        return
    }

    if ($mode -eq 'Review') {
        $context = Read-Summary Context
        $safety = Get-Safety $context
        # A new warning, reboot or power change breaks the reuse window across all topics.
        $last = $null
        if (-not $Refresh -and $context.BootUtc -notin @('Unavailable','Access denied')) {
            foreach ($item in $state.Records) {
                if (-not (Test-Recent $item) -or $item.Safety -ne $safety -or
                    -not (Test-SameContext $item.Context $context)) { break }
                if ($item.Focus -eq $Focus -and $item.Workload -eq $Workload -and
                    $item.PowerMode -eq $PowerMode) {
                    if ($item.Id -eq $state.Records[0].Id -or $item.Decision -ne 'Pending') { $last=$item }
                    break
                }
            }
        }
        if ($last) {
            Show-Result 'Reused' $last $state.Records
            return
        }
        $row = [pscustomobject][ordered]@{
            Id=[guid]::NewGuid().ToString('N').Substring(0,12); Utc=$stamp
            Focus=$Focus; Workload=$Workload; PowerMode=$PowerMode
            Context=$context; Safety=$safety; Measurements=$null
            Decision='Pending'; Verdict=$null; Finding=$null
            Outcome='None'; Measurement=$null; OutcomeUtc=$null
        }
        if ($safety -in @('Storage','SystemEvents')) {
            $row.Decision='Pause'; $row.Finding=$safety; $row.Verdict='Pause'
        } else {
            $row.Measurements = Read-Summary Measurements
            if ($safety -eq 'Incomplete') {
                $row.Decision='Measure'; $row.Finding='Incomplete'; $row.Verdict='NeedEvidence'
            }
        }
        # Keep 30 ordinary reviews plus the three possible distinct trials.
        $ordinary = 0
        $retained = foreach ($item in $state.Records) {
            if ($item.Decision -in $trialNames) { $item }
            elseif ($ordinary -lt 29) { $ordinary++; $item }
        }
        $state.Records = @($row) + @($retained | Where-Object { $null -ne $_ })
        $status = 'New'
    } else {
        $row = $state.Records | Where-Object { $_.Id -eq $Id } | Select-Object -First 1
        if (-not $row) { throw 'No matching review. Use -History to find the original ID.' }
        if ($mode -eq 'Decide') {
            if ($row.Decision -ne 'Pending') { throw 'Already decided. Use the stored decision.' }
            if ($row.Id -ne $state.Records[0].Id -or -not (Test-Recent $row)) {
                throw 'Review is stale. Review the current context before making a decision.'
            }
            if ($Verdict -eq 'Pause') { $Decision='Pause' }
            if ($Verdict -eq 'NeedEvidence' -and $Decision -ne 'Pause') { $Decision='Measure' }
            if ($Decision -in $trialNames) {
                $current = Read-Summary Context
                if ((Get-Safety $current) -ne 'Review' -or -not (Test-SameContext $current $row.Context)) {
                    throw 'Conditions changed. Refresh before proposing any trial.'
                }
                if ($state.Records | Where-Object { $_.Decision -eq $Decision -or $_.Outcome -eq 'Open' }) {
                    throw 'This trial was already proposed or another trial is open. Consult prior results.'
                }
                if ($Decision -eq 'BalancedOnBattery' -and ($current.PowerSource -ne 'Battery' -or
                    $row.PowerMode -ne 'Performance' -or $Finding -ne 'PowerMode')) {
                    throw 'First confirm Best performance on battery.'
                }
                if ($Decision -eq 'Display60Hz' -and ($current.ReportedDisplayHz -ne 120 -or
                    $current.PowerSource -ne 'Battery' -or $Finding -ne 'RefreshRate')) {
                    throw 'First verify the 120 Hz panel while unplugged.'
                }
                if ($Decision -eq 'StartupApp' -and ($row.Focus -ne 'Startup' -or $Finding -ne 'StartupImpact')) {
                    throw 'A startup issue and a confirmed optional high-impact app are required.'
                }
                $row.Outcome='Open'
            }
            $row.Decision=$Decision; $row.Verdict=$Verdict; $row.Finding=$Finding
            $status='Decided'
        } else {
            if ($row.Decision -notin $trialNames -or $row.Outcome -ne 'Open') {
                throw 'Only a pending trial can receive a result. Existing results are preserved.'
            }
            if ($Metric -or $PSBoundParameters.ContainsKey('Before') -or $PSBoundParameters.ContainsKey('After')) {
                if (-not $Metric -or -not $PSBoundParameters.ContainsKey('Before') -or
                    -not $PSBoundParameters.ContainsKey('After') -or $Outcome -eq 'Skipped') {
                    throw 'Supply metric, before and after together for a performed trial.'
                }
                # Apply unit checks to new results only. Older journals remain readable.
                if ($row.Decision -eq 'StartupApp' -and $Metric -ne 'Seconds') {
                    throw 'Use Seconds for startup time.'
                }
                if ($row.Decision -in @('BalancedOnBattery','Display60Hz') -and
                    $Metric -notin @('Watts','PercentPointsPerHour')) {
                    throw 'Use Watts or PercentPointsPerHour for battery drain. Report task timing separately.'
                }
                $row.Measurement = [ordered]@{ Metric=$Metric; Before=$Before; After=$After }
            }
            $row.Outcome=$Outcome; $row.OutcomeUtc=$stamp
            $status='Recorded'
        }
    }
    Save-Journal $state
    Show-Result $status $row $state.Records
} finally { $lock.Dispose() }
