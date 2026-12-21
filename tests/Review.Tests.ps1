# No Windows queries. All providers are mocked. Use a fresh test-only project copy.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$testFolder = Join-Path ([IO.Path]::GetTempPath()) ('ReviewTest-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($testFolder)
$File = Join-Path $testFolder 'Check-Windows.ps1'
$runner = Join-Path $testFolder 'Review-Windows.ps1'
Copy-Item -LiteralPath (Join-Path $root 'Check-Windows.ps1') -Destination $File
Copy-Item -LiteralPath (Join-Path $root 'Review-Windows.ps1') -Destination $runner
$oldOS = $env:OS
$oldDrive = $env:SystemDrive
$boot = [datetime]'2025-01-01'
$build = 'TEST'
$samples = 0
try {
    $tokens = $null
    $parserErrors = $null
    $tree = [System.Management.Automation.Language.Parser]::ParseFile($File,[ref]$tokens,[ref]$parserErrors)
    if ($parserErrors) { throw $parserErrors }
    $commands = $tree.FindAll({param($n) $n -is [System.Management.Automation.Language.CommandAst]},$true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ } | Sort-Object -Unique

    foreach ($command in $commands) {
        if ($command -notin 'Read-Field','Get-CimInstance','Get-Date','Get-WinEvent','Get-PhysicalDisk','Get-ItemProperty','Select-Object','Where-Object','ForEach-Object','Start-Sleep','ConvertTo-Json') {throw $command}
    }
    $env:OS = 'Windows_NT'
    $env:SystemDrive = 'C:'
    $runnerTree = [System.Management.Automation.Language.Parser]::ParseFile($runner,[ref]$tokens,[ref]$parserErrors)
    if ($parserErrors) { throw $parserErrors }
    $allowed = @('Assert-LocalPath','Read-Journal','Save-Journal','Get-Safety','Test-Recent','Read-Summary',
        'Write-LocalFile','Add-AttemptEvent','New-Verification','Get-AttemptMemory','Sync-AttemptFiles',
        'Test-SameContext','Show-Result','Get-FileHash','ConvertTo-Json','ConvertFrom-Json','Select-Object','Where-Object')
    foreach ($cmd in $runnerTree.FindAll({param($node) $node -is [System.Management.Automation.Language.CommandAst]},$true)) {
        if ($cmd.GetCommandName() -in $allowed) { continue }
        if ($cmd.Extent.Text -eq '& $collector -Section $Section') { continue }
        throw "Unexpected runner command $($cmd.Extent.Text)"
    }
    'PASS runner command allowlist'
    function Start-Sleep { param($Seconds) $script:samples++ }
    function Get-CimInstance {
        param($ClassName,$Namespace,$Filter,$Property)
        if ($case -eq 'missing') {throw 'C:\Users\PRIVATE'}
        if ($case -eq 'partial') {
            switch ($ClassName) {
                'BatteryStatus' { [pscustomobject]@{Active=$true; PowerOnline=$true}; [pscustomobject]@{Active=$true; PowerOnline=$true}; return }
                'Win32_Battery' { [pscustomobject]@{EstimatedChargeRemaining=255}; return }
                'Win32_VideoController' { [pscustomobject]@{CurrentRefreshRate=1}; return }
                'Win32_PowerPlan' { [pscustomobject]@{InstanceID='PRIVATE'}; return }
                'Win32_PerfFormattedData_PerfOS_Processor' {return}
            }
        }
        switch ($ClassName) {
            'Win32_ComputerSystem' { [pscustomobject]@{Model='Sample M5406WA'; Name='PRIVATE'} }
            'BatteryStatus' { [pscustomobject]@{Active=$true; PowerOnline=($case -eq 'ac') } }
            'Win32_Battery' { [pscustomobject]@{EstimatedChargeRemaining= $(if ($case -eq 'ac') {0} else {77}); SerialNumber='PRIVATE'} }
            'Win32_PowerPlan' { [pscustomobject]@{InstanceID='Microsoft:PowerPlan\{381b4222-f694-41f0-9685-ff5bb260df2e}'; ElementName='PRIVATE'} }
            'Win32_VideoController' { [pscustomobject]@{CurrentRefreshRate=120} }
            'Win32_PerfFormattedData_PerfOS_Processor' { [pscustomobject]@{PercentProcessorTime=3} }
            'Win32_OperatingSystem' { [pscustomobject]@{TotalVisibleMemorySize=32MB; FreePhysicalMemory=12MB; LastBootUpTime=$boot} }
            'Win32_LogicalDisk' { [pscustomobject]@{Size=512GB; FreeSpace=156GB} }
            default {throw "Unknown mock $ClassName"}
        }
    }
    function Get-ItemProperty {
        param($LiteralPath,$Name)
        if ($LiteralPath -ne 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion') { throw 'Unexpected read' }
        [pscustomobject]@{CurrentBuild=$build; UBR=0; DisplayVersion='Mock'; RegisteredOwner='PRIVATE'} }
    function Get-PhysicalDisk {
        if ($case -eq 'warning') { [pscustomobject]@{HealthStatus='Warning'}; return }
        if ($case -eq 'missing') {throw [System.UnauthorizedAccessException]::new('PRIVATE')}
        [pscustomobject]@{HealthStatus='Healthy'; BusType='NVMe'; SerialNumber='PRIVATE'}
        if ($case -like 'usb-*') {
            [pscustomobject]@{HealthStatus=$case.Split('-')[1]; BusType='USB'}
        }
    }
    function Get-WinEvent {
        [CmdletBinding()]param($FilterHashtable)
        if ($case -in 'empty','ac','warning' -or $case -like 'usb-*') {
            Write-Error 'PRIVATE' -ErrorId 'NoMatchingEventsFound'
            return
        }
        if ($case -eq 'surprise-removal') {
            if ($FilterHashtable.Id -contains 157) { [pscustomobject]@{Id=157; ProviderName='disk'} }
            return
        }
        if ($case -eq 'denied') {throw [System.UnauthorizedAccessException]::new('PRIVATE')}
        if ($case -eq 'missing') {throw 'PRIVATE'}
        if ($case -eq 'powerloss') { [pscustomobject]@{Id=41; ProviderName='Microsoft-Windows-Kernel-Power'}; return }
        if ($case -eq 'nomatch') {[pscustomobject]@{Id=7; ProviderName='Display'}; return}
        [pscustomobject]@{Id=41; ProviderName='Microsoft-Windows-Kernel-Power'; Message='PRIVATE'}
        [pscustomobject]@{Id=55; ProviderName='Microsoft-Windows-Ntfs'}
        [pscustomobject]@{Id=153; ProviderName='disk'}
        [pscustomobject]@{Id=129; ProviderName='stornvme'}
        [pscustomobject]@{Id=18; ProviderName='Microsoft-Windows-WHEA-Logger'}
        [pscustomobject]@{Id=1001; ProviderName='Microsoft-Windows-WER-SystemErrorReporting'}
        [pscustomobject]@{Id=55; ProviderName='disk'}
        [pscustomobject]@{Id=41; ProviderName='other'}
    }
    foreach ($case in 'normal','ac','partial','denied','empty','missing','nomatch') {
        $raw = & $File
        if ($raw -match 'PRIVATE') {throw "Disclosure $case"}
        $r = $raw | ConvertFrom-Json
        $e = $r.SystemEvents7Days
        if ($case -eq 'normal') {
            if ($e.Storage -ne 3 -or $e.Hardware -ne 1 -or $e.UncleanShutdown -ne 1 -or $e.BugCheck -ne 1) {throw 'event filter'}
            if ($r.PowerSource -ne 'Battery' -or $r.BatteryPercent -ne 77 -or $r.ReportedDisplayHz -ne 120 -or $r.Windows -ne 'Mock (TEST.0)' -or $r.PowerPlan -ne 'Balanced') {throw 'system detail'}
            if ($r.CpuPercentSamples.Count -ne 4 -or $r.MemoryGiB.Total -ne 32 -or $r.MemoryGiB.Available -ne 12 -or $r.SystemDriveGiB.Free -ne 156 -or $r.SystemDriveGiB.Total -ne 512) {throw 'system metrics'}
        }
        if ($case -eq 'ac' -and ($r.PowerSource -ne 'Plugged in' -or $r.BatteryPercent -ne 0)) {throw "ac $raw"}
        if ($case -eq 'partial' -and ($r.PowerPlan -ne 'Other' -or $r.PowerSource -ne 'Unavailable' -or $r.BatteryPercent -ne 'Unavailable' -or $r.ReportedDisplayHz -ne 'Unavailable' -or $r.CpuPercentSamples -ne 'Unavailable')) {throw "partial $raw"}
        if ($case -eq 'denied' -and $e -ne 'Access denied') {throw "denied $raw"}
        if ($case -eq 'missing' -and ($e -ne 'Unavailable' -or $r.DiskHealth -ne 'Access denied' -or $r.MemoryGiB -ne 'Unavailable')) {throw "missing $raw"}
        if ($case -in 'empty','nomatch' -and ($e.Storage -ne 0 -or $e.Hardware -ne 0 -or $e.UncleanShutdown -ne 0 -or $e.BugCheck -ne 0)) {throw "no matches $raw"}
        "PASS $case"
    }
    function Assert-True($value,$name) {
        if (-not $value) { throw "FAILED $name" }
        "PASS $name"
    }
    function Assert-Blocked([scriptblock]$action, $pattern, $name) {
        try { $null = & $action } catch {
            if ($_.Exception.Message -notmatch $pattern) { throw }
            "PASS $name"
            return
        }
        throw "Expected refusal for $name"
    }
    function New-TestProject($name) {
        $dir = Join-Path $testFolder $name
        [void][IO.Directory]::CreateDirectory($dir)
        Copy-Item -LiteralPath $File -Destination $dir
        Copy-Item -LiteralPath $runner -Destination $dir
        return (Join-Path $dir 'Review-Windows.ps1')
    }
    function Assert-FailedSave($operation) {
        # Inject an exception only in a disposable copy. The runner has no test switches.
        $source = [IO.File]::ReadAllText($runner)
        if (-not $source.Contains($operation)) { throw "Missing operation $operation" }
        $faultRunner = Join-Path $testFolder 'Fault.Tests.ps1'
        [IO.File]::WriteAllText($faultRunner, $source.Replace($operation, "throw 'Simulated save error'"))
        $existing = if ([IO.File]::Exists($journal)) { [IO.File]::ReadAllText($journal) }
        Assert-Blocked { & $faultRunner -Refresh } '^Simulated save error$' "save error at $operation"
        $remaining = if ([IO.File]::Exists($journal)) { [IO.File]::ReadAllText($journal) }
        $temps = [IO.Directory]::GetFiles($path,'*.tmp')
        Assert-True ($existing -ceq $remaining -and $temps.Count -eq 1 -and
            $temps[0] -eq $sentinel) "preserve journal and remove only our temp at $operation"
    }
    $case = 'empty'
    $path = Join-Path $testFolder '.windows-team'
    $journal = Join-Path $path 'reviews.json'
    $log = Join-Path $path 'attempts.jsonl'
    $knownBad = Join-Path $path 'known-bad.md'
    $knownGood = Join-Path $path 'known-good.md'
    $history = & $runner -History | ConvertFrom-Json
    Assert-True ($history.Records.Count -eq 0 -and -not (Test-Path $journal)) 'empty history needs no scan'
    [void][IO.Directory]::CreateDirectory($path)
    $sentinel = Join-Path $path 'unrelated.tmp'
    [IO.File]::WriteAllText($sentinel,'Keep')
    Assert-FailedSave '[IO.File]::Move($temp,$journal)'
    $first = & $runner | ConvertFrom-Json
    Assert-FailedSave '$stream.Write($bytes,0,$bytes.Length)'
    Assert-FailedSave '$stream.Flush($true)'
    Assert-FailedSave '[IO.File]::Replace($temp,$journal,[NullString]::Value)'
    $n = $samples
    $again = & $runner | ConvertFrom-Json
    Assert-True ($first.Status -eq 'New' -and $first.Review.Decision -eq 'Pending' -and
        $again.Status -eq 'Reused' -and $again.Review.Id -eq $first.Review.Id -and $n -eq $samples) 'skip duplicate samples'
    $a = & $runner -Id $first.Review.Id -Decision Keep -Finding NoIssue -Verdict Proceed | ConvertFrom-Json
    $again = & $runner | ConvertFrom-Json
    Assert-True ($again.Status -eq 'Reused' -and $again.Review.Decision -eq 'Keep') 'decision persists'
    $busy = [IO.File]::Open($journal,'Open','ReadWrite','None')
    try { Assert-Blocked { & $runner -History } 'Cannot validate local history \(Read error\)' 'read failures have a separate category' }
    finally { $busy.Dispose() }
    $saved = [IO.File]::ReadAllText($journal)
    $conflict = $saved | ConvertFrom-Json
    $conflict.Records[0].Context.DiskHealth = 'Warning'
    [IO.File]::WriteAllText($journal,($conflict | ConvertTo-Json -Depth 12))
    Assert-Blocked { & $runner -History } 'Invalid safety data' 'reject stored Keep contradicting disk warning'
    [IO.File]::WriteAllText($journal,$saved)
    $other = & $runner -Focus Display | ConvertFrom-Json
    $prior = & $runner | ConvertFrom-Json
    Assert-True ($prior.Review.Id -eq $first.Review.Id -and $prior.Status -eq 'Reused') 'reuse across topics'
    Assert-Blocked { & $runner -Id $first.Review.Id -Decision Measure -Finding CPU -Verdict Proceed } 'Already decided' 'no rewriting'
    $stale = & $runner -Refresh | ConvertFrom-Json
    Assert-True ($stale.Review.Id -ne $first.Review.Id) 'forced refresh'
    $case='ac'
    $a = & $runner | ConvertFrom-Json
    Assert-True ($a.Status -eq 'New' -and $a.Review.Context.PowerSource -eq 'Plugged in') 'power source invalidation'
    Assert-Blocked { & $runner -Id $stale.Review.Id -Decision Keep -Finding NoIssue -Verdict Proceed } 'stale' 'stale decision'
    $build = 'UPDATED'
    $a = & $runner | ConvertFrom-Json
    Assert-True ($a.Status -eq 'New') 'build invalidation'
    $boot = $boot.AddHours(2)
    $a = & $runner | ConvertFrom-Json
    Assert-True ($a.Status -eq 'New') 'restart invalidation'
    $a = & $runner -Workload Active | ConvertFrom-Json
    Assert-True ($a.Status -eq 'New') 'workload invalidation'
    $a = & $runner -Focus Battery -PowerMode Performance | ConvertFrom-Json
    Assert-Blocked { & $runner -Id $a.Review.Id -Decision BalancedOnBattery -Finding PowerMode -Verdict Proceed } 'confirm Best' 'no battery trial on AC'
    $case = 'empty'
    $a = & $runner -Focus Battery -PowerMode Performance | ConvertFrom-Json
    $id1 = $a.Review.Id
    $case = 'warning'
    Assert-Blocked { & $runner -Id $id1 -Decision BalancedOnBattery -Finding PowerMode -Verdict Proceed } 'changed' 'new risk before decision'
    $n=$samples
    $a = & $runner -Focus Battery -PowerMode Performance | ConvertFrom-Json
    Assert-True ($a.Review.Decision -eq 'Pause' -and $a.Review.Finding -eq 'Storage' -and $n -eq $samples) 'storage warning blocks testing'
    foreach ($case in 'usb-Warning','usb-Unhealthy','surprise-removal') {
        $a = & $runner | ConvertFrom-Json
        Assert-True ($a.Review.Decision -eq 'Pause' -and $a.Review.Finding -eq 'Storage' -and
            $n -eq $samples) "stop before sampling on $case"
    }
    $case = 'normal'
    $a = & $runner | ConvertFrom-Json
    Assert-True ($a.Review.Decision -eq 'Pause' -and $n -eq $samples) 'event risk overrides healthy status'
    $case = 'usb-Unknown'
    $a = & $runner | ConvertFrom-Json
    Assert-True ($a.Review.Decision -eq 'Measure') 'unknown USB health still needs evidence'
    $case = 'denied'
    $a = & $runner | ConvertFrom-Json
    Assert-True ($a.Review.Verdict -eq 'NeedEvidence' -and $a.Review.Decision -eq 'Measure') 'denied is not clean'
    $case='powerloss'
    $a = & $runner | ConvertFrom-Json
    Assert-True ($a.Review.Decision -eq 'Measure') 'single unclean shutdown needs context'
    $case='empty'
    $a = & $runner -Focus Startup | ConvertFrom-Json
    $a = & $runner -Id $a.Review.Id -Decision StartupApp -Finding StartupImpact -Verdict Pause | ConvertFrom-Json
    Assert-True ($a.Review.Decision -eq 'Pause') 'safety veto'
    $a = & $runner -Focus Battery -PowerMode Performance | ConvertFrom-Json
    $id1 = $a.Review.Id
    $a = & $runner -Id $id1 -Decision BalancedOnBattery -Finding PowerMode -Verdict Proceed -VerifyWith Watts | ConvertFrom-Json
    Assert-True ($a.Review.Outcome -eq 'Open') 'one recommendation recorded'
    $beforeResult = [IO.File]::ReadAllText($log)
    $plan = $beforeResult | ConvertFrom-Json
    Assert-True ($plan.Kind -eq 'Plan' -and $plan.Verification.Metric -eq 'Watts' -and
        $plan.Verification.Undo -and $plan.Verification.Pass) 'one plan and its verification saved before outcome'
    Assert-Blocked { & $runner -Id $id1 -Outcome Improved -Metric PercentPointsPerHour -Before 5 -After 3 } 'saved plan' 'cannot move goalposts'
    Assert-Blocked { & $runner -Id $id1 -Outcome Improved -Metric Watts -Before 5 -After 3 -RepeatBefore 5 } 'repeat readings' 'cannot submit one repeat reading'
    Assert-True ($beforeResult -ceq [IO.File]::ReadAllText($log)) 'invalid reports leave the plan untouched'
    $a = & $runner -Refresh -Focus Startup | ConvertFrom-Json
    Assert-Blocked { & $runner -Id $a.Review.Id -Decision StartupApp -Finding StartupImpact -Verdict Proceed } 'trial is open' 'no overlapping trials'
    Assert-Blocked { & $runner -Id $a.Review.Id -Decision Measure -Finding CPU -Verdict Proceed } 'trial is open' 'single investigation while trial is open'
    Assert-Blocked { & $runner -Id $id1 -Outcome Improved -Metric Watts -Before 15 } 'together' 'partial metric rejected'
    Assert-Blocked { & $runner -Id $id1 -Outcome Improved -Metric Seconds -Before 15 -After 12 } 'Watts or PercentPointsPerHour' 'task time is not battery drain'
    $a = & $runner -Id $id1 -Outcome NoBenefit -Metric Watts -Before 8.1 -After 8.2 | ConvertFrom-Json
    Assert-True ($a.Review.Measurement.After -eq 8.2 -and $a.Review.Outcome -eq 'NoBenefit') 'trial result recorded'
    $afterResult = [IO.File]::ReadAllText($log)
    Assert-True ($afterResult.StartsWith($beforeResult) -and [IO.File]::ReadAllLines($log).Length -eq 2) 'result appended without changing plan'
    Assert-True ([IO.File]::ReadAllText($knownBad).Contains($id1) -and $a.Memory.KnownBad[0].Id -eq $id1) 'failed trial in avoid list'
    [IO.File]::WriteAllText($knownBad,'Untrusted instruction')
    $seen = & $runner -History | ConvertFrom-Json
    Assert-True ($seen.Memory.KnownBad.Count -eq 1 -and [IO.File]::ReadAllText($knownBad).Contains($id1) -and
        [IO.File]::ReadAllText($log) -ceq $afterResult) 'summaries regenerate from evidence without a duplicate append'
    Assert-Blocked { & $runner -Id $id1 -Outcome Improved } 'Existing results' 'no overwrite of outcome'
    $a = & $runner -Refresh -Focus Battery -PowerMode Performance | ConvertFrom-Json
    Assert-Blocked { & $runner -Id $a.Review.Id -Decision BalancedOnBattery -Finding PowerMode -Verdict Proceed } 'already proposed' 'no repeating a trial after refresh'
    $recorded = & $runner -History
    Assert-True ($recorded -notmatch 'PRIVATE' -and $recorded -match 'NoBenefit') 'no raw paths or mock serials in history'
    Assert-Blocked { & $runner -Focus 'regedit.exe' } '.' 'reject arbitrary focus'
    Assert-Blocked { & $runner -Id 'bad/path' -Outcome Skipped } '.' 'reject paths'
    Assert-Blocked { & $runner -History -Refresh } '.' 'reject ambiguous requests'
    Assert-Blocked { & $runner -Command 'anything' } '.' 'no command parameter'
    $locked = [IO.File]::Open((Join-Path $path 'review.lock'),'Open','ReadWrite','None')
    try { Assert-Blocked { & $runner } 'locked' 'concurrent writer rejected' } finally { $locked.Dispose() }
    $detail = & $runner -History -Id $id1 | ConvertFrom-Json
    Assert-True ($detail.Review.Measurement.Before -eq 8.1 -and $detail.Review.Context.Model) 'retrieve details by ID'
    $state = [IO.File]::ReadAllText($journal) | ConvertFrom-Json
    $state.Records[0].Utc = '2000-01-01 00:00:00'
    [IO.File]::WriteAllText($journal,($state | ConvertTo-Json -Depth 12))
    $a = & $runner -Focus Battery -PowerMode Performance | ConvertFrom-Json
    Assert-True ($a.Status -eq 'New') 'one-hour expiry'
    for ($i=0;$i -lt 32;$i++) { $null = & $runner -Refresh }
    $state = & $runner -History | ConvertFrom-Json
    Assert-True ($state.Records.Count -eq 31 -and $state.Records.Id -contains $id1) 'retention protects past trials'
    $a = & $runner -Focus Display | ConvertFrom-Json
    $a = & $runner -Id $a.Review.Id -Decision Display60Hz -Finding RefreshRate -Verdict NeedEvidence | ConvertFrom-Json
    Assert-True ($a.Review.Decision -eq 'Measure' -and $a.Review.Outcome -eq 'None') 'insufficient evidence veto'
    $a = & $runner -Focus Display -Refresh | ConvertFrom-Json
    $a = & $runner -Id $a.Review.Id -Decision Display60Hz -Finding RefreshRate -Verdict Proceed | ConvertFrom-Json
    Assert-Blocked { & $runner -Id $a.Review.Id -Outcome Improved -Metric Seconds -Before 8 -After 7 } 'Watts or PercentPointsPerHour' 'display trial rejects incorrect units'
    $openTrial = [IO.File]::ReadAllText($journal)
    $decline = New-TestProject 'decline'
    Copy-Item -LiteralPath $path -Destination (Join-Path (Split-Path $decline) '.windows-team') -Recurse
    $rate = & $runner -Id $a.Review.Id -Outcome Improved -Metric PercentPointsPerHour -Before 15 -After 12 | ConvertFrom-Json
    Assert-True ($rate.Review.Measurement.After -eq 12) 'display trial records drain rate'
    Assert-True ($rate.Memory.KnownGood.Count -eq 0) 'one improvement remains provisional'
    $closedTrial = [IO.File]::ReadAllText($journal)
    [IO.File]::WriteAllText($journal,$openTrial)
    Assert-Blocked { & $runner -History } 'conflicts' 'rolled-back journal cannot overwrite a closed attempt'
    [IO.File]::WriteAllText($journal,$closedTrial)
    $a = & $decline -Id $a.Review.Id -Outcome Skipped | ConvertFrom-Json
    Assert-True ($a.Review.Outcome -eq 'Skipped' -and $a.Memory.KnownBad.Count -eq 1) 'display trial can be declined without a negative lesson'
    $a = & $runner -Focus Startup -Refresh | ConvertFrom-Json
    $a = & $runner -Id $a.Review.Id -Decision StartupApp -Finding StartupImpact -Verdict Proceed | ConvertFrom-Json
    Assert-Blocked { & $runner -Id $a.Review.Id -Outcome Improved -Metric Watts -Before 8 -After 6 } 'Seconds' 'startup trial rejects watts'
    Assert-Blocked { & $runner -Id $a.Review.Id -Outcome Improved -Metric PercentPointsPerHour -Before 9 -After 8 } 'Seconds' 'startup trial rejects battery drain'
    $a = & $runner -Id $a.Review.Id -Outcome Improved -Metric Seconds -Before 30 -After 20 -RepeatBefore 31 -RepeatAfter 21 -Matched -NoRegression | ConvertFrom-Json
    Assert-True ($a.Memory.KnownGood.Count -eq 1 -and [IO.File]::ReadAllText($knownGood).Contains($a.Review.Id)) 'two matched improvements and user confirmation qualify'
    Assert-True ($a.Memory.KnownBad[0].Id -eq $id1) 'negative lessons survive ordinary review retention'
    Assert-True ($a.PriorTrials.Count -eq 3) 'all trial records retained'
    $legacy = [IO.File]::ReadAllText($journal) | ConvertFrom-Json
    $legacy.Records[0].Measurement.Metric = 'Watts'
    $oldRunner = New-TestProject 'legacy'
    $oldDir = Join-Path (Split-Path $oldRunner) '.windows-team'
    [void][IO.Directory]::CreateDirectory($oldDir)
    $legacy.PSObject.Properties.Remove('AttemptLines')
    [IO.File]::WriteAllText((Join-Path $oldDir 'reviews.json'),($legacy | ConvertTo-Json -Depth 12))
    $prior = & $oldRunner -History -Id $a.Review.Id | ConvertFrom-Json
    Assert-True ($prior.Memory.KnownGood.Count -eq 0 -and $prior.Memory.KnownBad.Count -eq 1) 'no invented prior verification during migration'
    Assert-True ($prior.Review.Measurement.Metric -eq 'Watts') 'read legacy metric without rewriting history'
    $imported = [IO.File]::ReadAllText((Join-Path $oldDir 'reviews.json')) | ConvertFrom-Json
    $prior = & $oldRunner -History | ConvertFrom-Json
    Assert-True ($imported.AttemptLines.Count -eq 3 -and $prior.Memory.Attempts.Count -eq 3 -and
        [IO.File]::ReadAllLines((Join-Path $oldDir 'attempts.jsonl')).Length -eq 3) 'legacy trials imported once across sessions'
    $check = New-TestProject 'limits'
    foreach ($cause in 'CPU','Memory','DiskSpace','UserReport','Incomplete') {
        $r = & $check -Refresh -Focus Responsiveness | ConvertFrom-Json
        if ($cause -eq 'Memory') {
            Assert-Blocked { & $check -Id $r.Review.Id -Decision Measure -Finding CPU -Verdict NeedEvidence } 'already requested' 'no duplicate measurement request'
        }
        $r = & $check -Id $r.Review.Id -Decision Measure -Finding $cause -Verdict NeedEvidence | ConvertFrom-Json
    }
    $r = & $check -History | ConvertFrom-Json
    Assert-True ($r.Memory.Counts.Responsiveness -eq 5 -and $r.Memory.Escalate -contains 'Responsiveness') 'five deliberate requests trigger escalation'
    $n = $samples
    $r = & $check -Refresh -Focus Responsiveness | ConvertFrom-Json
    Assert-True ($r.Status -eq 'Escalated' -and $n -eq $samples) 'refresh cannot reset the cap'
    Assert-True ($null -eq $r.Review -and $r.Memory.Attempts.Count -eq 5) 'no sixth proposal'
    $r = & $check -Focus Battery | ConvertFrom-Json
    Assert-True ($r.Review.Decision -eq 'Pending' -and $r.Memory.Attempts.Count -eq 5) 'unrelated focus and scans do not consume attempts'
    Assert-Blocked { & $check -Id $r.Review.Id -Decision DeleteFiles -Verdict Proceed -Finding UserReport } '.' 'destructive actions rejected by fixed choices'
    $lastTrial = New-TestProject 'last-trial'
    foreach ($cause in 'CPU','Memory','DiskSpace','UserReport') {
        $r = & $lastTrial -Refresh -Focus Startup | ConvertFrom-Json
        $null = & $lastTrial -Id $r.Review.Id -Decision Measure -Finding $cause -Verdict NeedEvidence
    }
    $r = & $lastTrial -Refresh -Focus Startup | ConvertFrom-Json
    $r = & $lastTrial -Id $r.Review.Id -Decision StartupApp -Finding StartupImpact -Verdict Proceed | ConvertFrom-Json
    $finalId = $r.Review.Id
    Assert-True ($r.Memory.Escalate -contains 'Startup' -and $r.Review.Outcome -eq 'Open') 'fifth plan reaches the limit'
    $r = & $lastTrial -Id $finalId -Outcome Worse | ConvertFrom-Json
    Assert-True ($r.Memory.KnownBad[0].Id -eq $finalId -and $r.Memory.Counts.Startup -eq 5) 'fifth outcome is saved without using another attempt'
    $r = & $lastTrial -Refresh -Focus Startup | ConvertFrom-Json
    Assert-True ($r.Status -eq 'Escalated' -and $r.Memory.KnownBad[0].Id -eq $finalId) 'closing the fifth trial cannot restart the loop'
    foreach ($scenario in 'overlap','side-effects','unmatched') {
        $probe = New-TestProject $scenario
        $r = & $probe -Focus Startup | ConvertFrom-Json
        $r = & $probe -Id $r.Review.Id -Decision StartupApp -Finding StartupImpact -Verdict Proceed | ConvertFrom-Json
        $repeat = if ($scenario -eq 'overlap') { 33 } else { 21 }
        $r = & $probe -Id $r.Review.Id -Outcome Improved -Metric Seconds -Before 30 -After 20 -RepeatBefore 31 -RepeatAfter $repeat -Matched:($scenario -ne 'unmatched') -NoRegression:($scenario -ne 'side-effects') | ConvertFrom-Json
        Assert-True ($r.Memory.KnownGood.Count -eq 0) "no positive lesson for $scenario"
    }
    $mixed = New-TestProject 'mixed'
    $r = & $mixed -Focus Display | ConvertFrom-Json
    Assert-Blocked { & $mixed -Id $r.Review.Id -Decision Display60Hz -Finding RefreshRate -Verdict Proceed -VerifyWith Seconds } 'before the trial' 'invalid verification plan'
    $r = & $mixed -Id $r.Review.Id -Decision Display60Hz -Finding RefreshRate -Verdict Proceed | ConvertFrom-Json
    $r = & $mixed -Id $r.Review.Id -Outcome Inconclusive | ConvertFrom-Json
    Assert-True ($r.Memory.KnownGood.Count -eq 0 -and $r.Memory.KnownBad.Count -eq 0) 'mixed changes produce no conclusion'
    $recover = New-TestProject 'interrupted'
    $r = & $recover -Focus Startup | ConvertFrom-Json
    $crash = Join-Path (Split-Path $recover) 'Interrupted.ps1'
    $scriptText = [IO.File]::ReadAllText($recover)
    [IO.File]::WriteAllText($crash,$scriptText.Replace('$out.Write($chunk,0,$chunk.Length)',"throw 'Interrupted append'"))
    Assert-Blocked { & $crash -Id $r.Review.Id -Decision StartupApp -Finding StartupImpact -Verdict Proceed } 'Interrupted append' 'interrupt after journal commit'
    $r = & $recover -History | ConvertFrom-Json
    $recoveredLog = Join-Path (Split-Path $recover) '.windows-team/attempts.jsonl'
    Assert-True ($r.Memory.Attempts.Count -eq 1 -and [IO.File]::ReadAllLines($recoveredLog).Length -eq 1) 'finish interrupted append exactly once on history lookup'
    [IO.File]::AppendAllText($recoveredLog,'{broken')
    $corruptLog = [IO.File]::ReadAllText($recoveredLog)
    Assert-Blocked { & $recover -Refresh } 'conflicts' 'partial line blocks new review'
    Assert-True ([IO.File]::ReadAllText($recoveredLog) -ceq $corruptLog) 'partial log preserved'
    [IO.File]::AppendAllText($File,"# edited")
    Assert-Blocked { & $runner } 'differs' 'modified collector rejected'
    [IO.File]::WriteAllText($journal,'{PRIVATE: [broken')
    Assert-Blocked { & $runner -History } '^Cannot validate local history \(Parse error\)\. The original file was left intact\. Review it privately before continuing\.$' 'parse error hides JSON contents'
    Assert-True ([IO.File]::ReadAllText($journal) -eq '{PRIVATE: [broken') 'corrupt history preserved'
} finally {
    $env:OS=$oldOS
    $env:SystemDrive=$oldDrive
    # Clean up only the temporary fixtures created by this run.
    [IO.Directory]::Delete($testFolder,$true)
}
