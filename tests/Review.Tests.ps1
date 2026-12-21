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
    $a = & $runner -Id $id1 -Decision BalancedOnBattery -Finding PowerMode -Verdict Proceed | ConvertFrom-Json
    Assert-True ($a.Review.Outcome -eq 'Open') 'one recommendation recorded'
    $a = & $runner -Refresh -Focus Startup | ConvertFrom-Json
    Assert-Blocked { & $runner -Id $a.Review.Id -Decision StartupApp -Finding StartupImpact -Verdict Proceed } 'already proposed' 'no overlapping trials'
    Assert-Blocked { & $runner -Id $id1 -Outcome Improved -Metric Watts -Before 15 } 'together' 'partial metric rejected'
    Assert-Blocked { & $runner -Id $id1 -Outcome Improved -Metric Seconds -Before 15 -After 12 } 'Watts or PercentPointsPerHour' 'task time is not battery drain'
    $a = & $runner -Id $id1 -Outcome NoBenefit -Metric Watts -Before 8.1 -After 8.2 | ConvertFrom-Json
    Assert-True ($a.Review.Measurement.After -eq 8.2 -and $a.Review.Outcome -eq 'NoBenefit') 'trial result recorded'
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
    $rate = & $runner -Id $a.Review.Id -Outcome Improved -Metric PercentPointsPerHour -Before 15 -After 12 | ConvertFrom-Json
    Assert-True ($rate.Review.Measurement.After -eq 12) 'display trial records drain rate'
    [IO.File]::WriteAllText($journal,$openTrial)
    $a = & $runner -Id $a.Review.Id -Outcome Skipped | ConvertFrom-Json
    Assert-True ($a.Review.Outcome -eq 'Skipped') 'display trial can be declined'
    $a = & $runner -Focus Startup -Refresh | ConvertFrom-Json
    $a = & $runner -Id $a.Review.Id -Decision StartupApp -Finding StartupImpact -Verdict Proceed | ConvertFrom-Json
    Assert-Blocked { & $runner -Id $a.Review.Id -Outcome Improved -Metric Watts -Before 8 -After 6 } 'Seconds' 'startup trial rejects watts'
    Assert-Blocked { & $runner -Id $a.Review.Id -Outcome Improved -Metric PercentPointsPerHour -Before 9 -After 8 } 'Seconds' 'startup trial rejects battery drain'
    $a = & $runner -Id $a.Review.Id -Outcome Improved -Metric Seconds -Before 30 -After 20 | ConvertFrom-Json
    Assert-True ($a.PriorTrials.Count -eq 3) 'all trial records retained'
    $legacy = [IO.File]::ReadAllText($journal) | ConvertFrom-Json
    $legacy.Records[0].Measurement.Metric = 'Watts'
    [IO.File]::WriteAllText($journal,($legacy | ConvertTo-Json -Depth 12))
    $prior = & $runner -History -Id $a.Review.Id | ConvertFrom-Json
    Assert-True ($prior.Review.Measurement.Metric -eq 'Watts') 'read legacy metric without rewriting history'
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
