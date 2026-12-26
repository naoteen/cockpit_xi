param([switch]$Render,[switch]$Benchmark,[switch]$Regression)
. "$PSScriptRoot\Common.ps1"
$report = Join-Path $root 'docs\mk2'
New-Item -ItemType Directory -Force -Path $report | Out-Null
$old = $env:MK2_REPORT
try {
    $env:MK2_REPORT = $report
    foreach ($phase in @('1','2','3','endurance','assets','view')) {
        $file = Join-Path $report "phase$phase.txt"
        & $tools.godot --headless --path $project --fixed-fps 60 --quit-after 24000 --script "res://tests/mk2_$phase.gd" -- --test *> $file
        if ($LASTEXITCODE -or (Select-String 'ERROR:|^FAIL ' $file -Quiet) -or !(Select-String 'MK2 FAILURES 0' $file -Quiet)) {
            throw "Check $file"
        }
        Write-Output "PASS Mk.II $phase"
    }
    if ($Render -or $Benchmark) {
        $file=Join-Path $report 'render.txt'
        $flags=@('--fixed-fps','60')
        $options=@('--test','--hd')
        if ($Benchmark) {
            $flags=@('--max-fps','60','--disable-vsync')
            $options+='--benchmark'
            $file=Join-Path $report 'perf.txt'
        }
        $exe = $tools.godot -replace '_console\.exe$', '.exe'
        $proc=Start-Process -FilePath $exe -WindowStyle Hidden -PassThru -ArgumentList "--path `"$project`" --audio-driver Dummy --log-file `"$file`" $flags --quit-after 3200 --script res://tests/mk2_view.gd -- $options"
        $samples=@()
        while (!$proc.WaitForExit(950)) {
            if (!$Benchmark){ continue }
            $mem=Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUProcessMemory -Filter "Name LIKE 'pid_$($proc.Id)_%'" -ErrorAction SilentlyContinue
            if ($mem) {
                $samples += [PSCustomObject]@{time_s=((Get-Date)-$proc.StartTime).TotalSeconds
                    dedicated_mib=($mem | Measure-Object DedicatedUsage -Sum).Sum/1MB
                    shared_mib=($mem | Measure-Object SharedUsage -Sum).Sum/1MB}
            }
        }
        if ($samples.Count){$samples | Export-Csv (Join-Path $report 'vram.csv')}
        if ($proc.ExitCode -or (Select-String 'ERROR:|^FAIL ' $file -Quiet) -or !(Select-String 'MK2 FAILURES 0' $file -Quiet)) { throw "Check $file" }
    }
    if ($Regression) { & "$PSScriptRoot\Test-Headless.ps1" }
} finally {
    $env:MK2_REPORT = $old
}
