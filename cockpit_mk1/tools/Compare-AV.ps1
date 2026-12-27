param([string]$Project = "$PSScriptRoot\..\apps\cockpit_mk1",
    [string]$Engine = "$PSScriptRoot\..\runs\setup\godot-4.8\Godot_v4.8-stable_win64.exe",
    [string]$Label = 'after', [string[]]$Views = @('day','left','down','facility','ir'),
    [switch]$Small,[int]$Seconds=0,[string]$Extra='')
$ErrorActionPreference='Stop'
if (!(Test-Path -LiteralPath $Engine)) {
    $local = Get-Content "$PSScriptRoot\..\tools.local.json" -Encoding UTF8 -Raw | ConvertFrom-Json
    $Engine = $local.godot -replace '_console\.exe$', '.exe'
}
New-Item -ItemType Directory -Force "$PSScriptRoot\..\runs\setup" | Out-Null
$dir=(Resolve-Path "$PSScriptRoot\..\docs\av").Path
$project=(Resolve-Path $Project).Path
$env:TERN_REVISION="$(git rev-parse HEAD) + worktree $Label"
$env:APPDATA=(Resolve-Path "$PSScriptRoot\..\runs\setup").Path
$env:LOCALAPPDATA=$env:APPDATA
foreach ($view in $Views) {
    $name="$Label-$view"
    $env:TERN_CAPTURE="$dir\$name"
    $log="$env:APPDATA\$name.log"
    $scene='--script res://tests/capture_av.gd'
    $preset=$view
    $opts=if($Small){''}else{' --hd'}
    if ($view -eq 'ir') { $preset='day'; $opts+=' --ir' }
    if ($Seconds) {
        $scene='res://scenes/hud_preview.tscn'
        $opts+=' "--measure-output='+$dir+'\'+$name+'-frames.json" --measure-seconds='+$Seconds
    }
    $run=Start-Process -FilePath $Engine -WindowStyle Hidden -PassThru -ArgumentList "--path ""$project"" --log-file ""$log"" $scene -- --preset=$preset $opts $Extra"
    $timer=[Diagnostics.Stopwatch]::StartNew()
    $samples=@()
    while (!$run.WaitForExit(750) -and $timer.Elapsed.TotalSeconds -lt (35+$Seconds)){
        if (!$Seconds){continue}
        $run.Refresh()
        $gpu=(& nvidia-smi --query-gpu=memory.used,utilization.gpu --format=csv,noheader,nounits | Select-Object -First 1) -split ','
        $mem=Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUProcessMemory -Filter "Name LIKE 'pid_$($run.Id)_%'" -ErrorAction SilentlyContinue
        $samples+=[PSCustomObject]@{t=$timer.Elapsed.TotalSeconds;cpu_seconds=$run.CPU;ram_mib=$run.WorkingSet64/1MB;gpu_percent=[int]$gpu[1];gpu_mib=[int]$gpu[0];dedicated_mib=if($mem){($mem | Measure-Object DedicatedUsage -Sum).Sum/1MB};shared_mib=if($mem){($mem | Measure-Object SharedUsage -Sum).Sum/1MB}}
    }
    if (!$run.HasExited){$run.Kill(); throw "Timeout $log"}
    Get-Content $log -TotalCount 12
    if ($run.ExitCode -or (Select-String -Path $log -Pattern 'ERROR:')){throw "Check $log"}
    if ($Seconds){
        $samples | Export-Csv "$dir\$name.csv"
        Get-Content "$dir\$name-frames.json"
    }
}
