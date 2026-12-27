param([switch]$Render,[switch]$Benchmark,[switch]$Regression)
. "$PSScriptRoot\Common.ps1"
$report = Join-Path $root 'docs\sfs'
New-Item -ItemType Directory -Force -Path $report | Out-Null
$old = $env:SFS_REPORT
function Assert-FlightResult($File,$Code) {
    if ($Code -or (Select-String 'ERROR:|^FAIL ' $File -Quiet) -or !(Select-String 'MK2 FAILURES 0' $File -Quiet)) {
        throw "Check $File"
    }
    Write-Output "PASS $File"
}
try {
    $env:SFS_REPORT = $report
    foreach ($case in @('5a','5b-30','5b-120','5b','5c','input','handling','transition','alignment','fast','turn','runway','energy','5d','jump','stand','penetration','envelope','support','balance','dock','view','jumpview','trip')) {
        $file = Join-Path $report "$case.txt"
        $test = $case.Split('-')[0]
        $freq = if ($case -eq '5b-30') {30} else {60}
        $options = @('--test')
        if ($case -eq '5b-120') {$options+='--120'}
        if ($case -eq 'dock') {$options+='--dock'}
        & $tools.godot --headless --path $project --fixed-fps $freq --quit-after 14000 --script "res://tests/sfs_$test.gd" -- @options *> $file
        Assert-FlightResult $file $LASTEXITCODE
        if ($freq -eq 30) {Copy-Item -LiteralPath "$report/circuit60.csv" -Destination "$report/circuit30.csv"}
    }
    $jobs=@()
    if ($Render) {$jobs+=@('render','loaded','render-fast','render-turn','render-runway','render-jump','render-dock')}
    if ($Benchmark) {$jobs+=@('perf','perf-loaded','perf-jump')}
    foreach ($job in $jobs) {
        $file=Join-Path $report "$job.txt"
        $test='view'
        $flags=@('--test','--hd')
        if ($job -match 'loaded') {$flags+='--loaded'}
        if ($job -match 'fast') {$test='fast'}
        if ($job -match 'turn') {$test='turn'}
        if ($job -match 'runway') {$test='runway'}
        if ($job -match 'jump') {$test='jumpview'}
        if ($job -match 'dock') {$test='dock';$flags+='--dock'}
        if ($job -match 'perf') {$flags+='--benchmark'}
        $exe=$tools.godot.Replace('_console.exe','.exe')
        $proc=Start-Process -FilePath $exe -WindowStyle Hidden -PassThru -ArgumentList "--path `"$project`" --audio-driver Dummy --log-file `"$file`" --max-fps 60 --disable-vsync --quit-after 5200 --script res://tests/sfs_$test.gd -- $flags"
        $samples=@()
        while (!$proc.WaitForExit(950)) {
            $mem=Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUProcessMemory -Filter "Name LIKE 'pid_$($proc.Id)_%'" -ErrorAction SilentlyContinue
            if ($mem) {
                $samples+=[PSCustomObject]@{time_s=((Get-Date)-$proc.StartTime).TotalSeconds;dedicated_mib=($mem | Measure-Object DedicatedUsage -Sum).Sum/1MB;shared_mib=($mem | Measure-Object SharedUsage -Sum).Sum/1MB}
            }
        }
        if ($samples.Count) {$samples | Export-Csv "$report/$job-vram.csv" -NoTypeInformation}
        Assert-FlightResult $file $proc.ExitCode
    }
    if ($Regression) { & "$PSScriptRoot\Test-Headless.ps1" }
} finally {
    $env:SFS_REPORT=$old
}
