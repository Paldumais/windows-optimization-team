[CmdletBinding(PositionalBinding=$false)]
param([ValidateSet('All','Context','Measurements')][string]$Section = 'All')

& {
    # Read-only, local Windows check. Only the final summary goes to the console.
    if ($env:OS -ne 'Windows_NT') {
        'Run this check in Windows PowerShell on the PC you want to review.'
        return
    }
    $ErrorActionPreference = 'Stop'
    $WarningPreference = 'SilentlyContinue'
    $ProgressPreference = 'SilentlyContinue'
    function Read-Field {
        param([scriptblock]$Query)
        try {
            $value = & $Query
            if ($null -eq $value -or "$value" -eq '') { return 'Unavailable' }
            return $value
        } catch {
            if ($_.CategoryInfo.Category -eq 'PermissionDenied' -or
                $_.Exception -is [System.UnauthorizedAccessException] -or
                $_.Exception.HResult -eq -2147024891) { return 'Access denied' }
            return 'Unavailable'
        }
    }
    $summary = [ordered]@{}
    if ($Section -ne 'Measurements') {
        $summary.Model = Read-Field { (Get-CimInstance Win32_ComputerSystem).Model }
        $summary.Windows = Read-Field {
            # One fixed, read-only lookup for the Windows revision. Never use reg.exe.
            $v = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name DisplayVersion,CurrentBuild,UBR
            if ($v.CurrentBuild -and $null -ne $v.UBR) {
                '{0} ({1}.{2})' -f $v.DisplayVersion, $v.CurrentBuild, $v.UBR
            }
        }
        $summary.PowerSource = Read-Field {
            $b = @(Get-CimInstance -Namespace root\wmi -ClassName BatteryStatus |
                Where-Object { $_.Active })
            if ($b.Count -eq 1 -and $null -ne $b[0].PowerOnline) {
                if ($b[0].PowerOnline) { 'Plugged in' } else { 'Battery' }
            }
        }
        $summary.PowerPlan = Read-Field {
            $plan = Get-CimInstance -Namespace root\cimv2\power -ClassName Win32_PowerPlan -Filter 'IsActive=True'
            if ($plan.InstanceID) {
                switch -Regex ($plan.InstanceID) {
                    '381b4222-f694-41f0-9685-ff5bb260df2e' { 'Balanced' }
                    '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c' { 'High performance' }
                    'a1841308-3541-4fab-bc81-f71556f20b4a' { 'Power saver' }
                    default { 'Other' }
                }
            }
        }
        $summary.ReportedDisplayHz = Read-Field {
            $rates = @(Get-CimInstance Win32_VideoController |
                Where-Object { $_.CurrentRefreshRate -gt 1 -and $_.CurrentRefreshRate -lt 1000 } |
                Select-Object -ExpandProperty CurrentRefreshRate)
            if ($rates.Count -eq 1) { $rates[0] }
        }
        $summary.DiskHealth = Read-Field {
            (Get-PhysicalDisk | ForEach-Object { [string]$_.HealthStatus }) -join ', '
        }
        $summary.SystemEvents7Days = Read-Field {
            $counts = [ordered]@{ Storage = 0; Hardware = 0; UncleanShutdown = 0; BugCheck = 0 }
            $filter = @{
                LogName = 'System'
                StartTime = (Get-Date).AddDays(-7)
                Id = 7, 17, 18, 19, 20, 41, 46, 51, 55, 129, 153, 157, 1001
            }
            try {
                Get-WinEvent -FilterHashtable $filter -ErrorAction Stop | ForEach-Object {
                    $id = $_.Id
                    switch -Regex ($_.ProviderName) {
                        '^(disk|storahci|stornvme|storport|iaStorAC|iaStorVD)$' {
                            if ($id -in 7, 51, 129, 153, 157) { $counts.Storage++ }
                        }
                        '^(Microsoft-Windows-)?Ntfs$' { if ($id -eq 55) { $counts.Storage++ } }
                        '^Microsoft-Windows-WHEA-Logger$' {
                            if ($id -in 17, 18, 19, 20, 46) { $counts.Hardware++ }
                        }
                        '^Microsoft-Windows-Kernel-Power$' { if ($id -eq 41) { $counts.UncleanShutdown++ } }
                        '^Microsoft-Windows-WER-SystemErrorReporting$' { if ($id -eq 1001) { $counts.BugCheck++ } }
                    }
                }
            } catch {
                if ($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*') { throw }
            }
            $counts
        }
        $summary.BootUtc = Read-Field {
            $boot = (Get-CimInstance Win32_OperatingSystem -Property LastBootUpTime).LastBootUpTime
            if ($boot) { $boot.ToUniversalTime().ToString('yyyy-MM-dd HH:mm:ss') }
        }
    }
    if ($Section -ne 'Context') {
        $summary.BatteryPercent = Read-Field {
            $b = @(Get-CimInstance Win32_Battery)
            if ($b.Count -eq 1 -and $null -ne $b[0].EstimatedChargeRemaining -and
                $b[0].EstimatedChargeRemaining -in 0..100) { $b[0].EstimatedChargeRemaining }
        }
        $summary.CpuPercentSamples = Read-Field {
            $samples = foreach ($i in 1..4) {
                Start-Sleep -Seconds 2
                $cpu = Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'"
                if ($null -ne $cpu.PercentProcessorTime) { $cpu.PercentProcessorTime }
            }
            if ($samples.Count -eq 4) { $samples }
        }
        $summary.MemoryGiB = Read-Field {
            $os = Get-CimInstance Win32_OperatingSystem
            if ($os.TotalVisibleMemorySize -gt 0 -and $null -ne $os.FreePhysicalMemory) {
                [ordered]@{
                    Available = [math]::Round($os.FreePhysicalMemory / 1MB, 1)
                    Total = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1)
                }
            }
        }
        $summary.SystemDriveGiB = Read-Field {
            $d = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'"
            if ($d.Size -gt 0 -and $null -ne $d.FreeSpace) {
                [ordered]@{
                    Free = [math]::Round($d.FreeSpace / 1GB, 1)
                    Total = [math]::Round($d.Size / 1GB, 1)
                }
            }
        }
    }
    $summary | ConvertTo-Json -Depth 4
}
