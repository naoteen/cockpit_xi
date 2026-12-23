param(
    [ValidateSet('game','llm')][string]$Case = 'game',
    [ValidateSet('industrial','legacy')][string]$Art = 'industrial',
    [ValidateRange(5,180)][int]$Seconds = 25,
    [switch]$HD,
    [int[]]$LlmProcessId = @()
)
. "$PSScriptRoot\Common.ps1"
if ($Case -eq 'llm' -and $LlmProcessId.Count -eq 0) {
    throw 'Pass -LlmProcessId with the PIDs running your local inference workload.'
}
if ($Case -eq 'game' -and $LlmProcessId.Count -gt 0) { throw 'Use -Case llm with inference process IDs.' }
$LlmProcessId = @($LlmProcessId | Select-Object -Unique)
foreach ($modelProcess in $LlmProcessId) { Get-Process -Id $modelProcess -ErrorAction Stop | Out-Null }

$measureDir = Join-Path $logs ('graphics-' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff') + "-$Case-$Art")
New-Item -ItemType Directory -Path $measureDir | Out-Null
$framesFile = Join-Path $measureDir 'frames.json'
$engineLog = Join-Path $measureDir 'engine.log'
$engine = $tools.godot -replace '_console\.exe$', '.exe'
if (!(Test-Path -LiteralPath $engine -PathType Leaf)) { throw "Missing Godot Windows editor binary: $engine" }
if (!(Test-Path -LiteralPath (Join-Path $project '.godot\imported'))) { Import-MkAssets }

function Measure-ProcessGpuMemory($Rows, [int[]]$Ids) {
    $values = [ordered]@{}
    foreach ($processId in $Ids) {
        $matchesForId = @($Rows | Where-Object { $_.Name -match "^pid_$($processId)_" })
        $values["$processId"] = if ($matchesForId.Count -eq 0) { $null } else {
            [ordered]@{
                dedicated_mib = [math]::Round((($matchesForId | Measure-Object DedicatedUsage -Sum).Sum / 1MB),2)
                shared_mib = [math]::Round((($matchesForId | Measure-Object SharedUsage -Sum).Sum / 1MB),2)
            }
        }
    }
    return $values
}

$nv = Get-Command nvidia-smi.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
$nvExe = if ($nv) { $nv.Source } else { Join-Path $env:ProgramFiles 'NVIDIA Corporation\NVSMI\nvidia-smi.exe' }
$nvAvailable = Test-Path -LiteralPath $nvExe -PathType Leaf
$flags = @('--path', ('"{0}"' -f $project), '--log-file', ('"{0}"' -f $engineLog),
    'res://scenes/hud_preview.tscn', '--', '--preset=facility', "--art=$Art",
    ('"--measure-output={0}"' -f $framesFile), "--measure-seconds=$Seconds")
if ($HD) { $flags += '--hd' }
$renderer = Start-Process -FilePath $engine -ArgumentList $flags -WindowStyle Hidden -PassThru
$timer = [System.Diagnostics.Stopwatch]::StartNew()
$rows = [System.Collections.Generic.List[object]]::new()
$counterError = $null
$timedOut = $false
try {
    while (!$renderer.HasExited -and $timer.Elapsed.TotalSeconds -lt ($Seconds+45)) {
        $processRows = @()
        if (!$counterError) {
            try {
                $processRows = @(Get-CimInstance -ClassName Win32_PerfFormattedData_GPUPerformanceCounters_GPUProcessMemory -OperationTimeoutSec 3 -ErrorAction Stop)
            } catch {
                $counterError = $_.Exception.Message
            }
        }
        $deviceRows = @()
        if ($nvAvailable) {
            $deviceRows = @(& $nvExe --query-gpu=index,memory.used,memory.total --format=csv,noheader,nounits 2>$null |
                ConvertFrom-Csv -Header gpu,used_mib,total_mib | Where-Object { $_.gpu -match '^\s*\d+\s*$' })
            if ($LASTEXITCODE -ne 0) { $nvAvailable = $false }
        }
        $activeModels = @()
        if ($LlmProcessId.Count) {
            $activeModels = @(Get-Process -Id $LlmProcessId -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Id)
        }
        $rows.Add([ordered]@{
            t_s = [math]::Round($timer.Elapsed.TotalSeconds,3)
            process = Measure-ProcessGpuMemory $processRows (@($renderer.Id) + $LlmProcessId)
            nvidia_device = $deviceRows
            llm_active_pids = $activeModels
        })
        Start-Sleep -Milliseconds 800
        $renderer.Refresh()
    }
    if (!$renderer.HasExited) {
        $timedOut = $true
        $renderer.Kill()
        $renderer.WaitForExit()
    }
}
finally {
    ConvertTo-Json -InputObject ($rows.ToArray()) -Depth 9 |
        Set-Content -LiteralPath (Join-Path $measureDir 'memory-samples.json') -Encoding utf8
}
if ($timedOut -or $renderer.ExitCode -ne 0 -or !(Test-Path -LiteralPath $framesFile)) {
    throw "Game measurement failed. See $engineLog"
}
$frames = Get-Content -LiteralPath $framesFile -Raw -Encoding UTF8 | ConvertFrom-Json
$peak = [ordered]@{}
foreach ($processId in (@($renderer.Id) + $LlmProcessId)) {
    $samples = @($rows | ForEach-Object { $_.process["$processId"] } | Where-Object { $null -ne $_ })
    $peak["$processId"] = if ($samples.Count) {
        [ordered]@{dedicated_mib=($samples | Measure-Object dedicated_mib -Maximum).Maximum
            shared_mib=($samples | Measure-Object shared_mib -Maximum).Maximum}
    } else { $null }
}
$result = [ordered]@{
    case = $Case
    frames = $frames
    dedicated_shared_peak_mib_by_process = $peak
    wddm_counter_error = $counterError
    llm_pids = $LlmProcessId
    llm_present_for_all_samples = if ($Case -eq 'llm') {
        @($rows | Where-Object { @($_.llm_active_pids).Count -lt $LlmProcessId.Count }).Count -eq 0
    } else { $null }
    gpu_samples = $rows.Count
    # Device-wide values include the OS, the game and other clients.
    nvidia_device_peak_mib = @($rows | ForEach-Object { $_.nvidia_device } |
        Where-Object { $_ -and $_.used_mib -match '^\s*\d+\s*$' -and $_.total_mib -match '^\s*\d+\s*$' } |
        Group-Object gpu | ForEach-Object {
            [ordered]@{gpu=[int]$_.Name; peak_mib=($_.Group | ForEach-Object { [int]$_.used_mib } |
                Measure-Object -Maximum).Maximum; total_mib=[int]$_.Group[0].total_mib}
        })
}
$result | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $measureDir 'summary.json') -Encoding utf8
[pscustomobject]@{Mode=$Case; Art=$Art; FPS=[math]::Round($frames.fps,2)
    P50ms=[math]::Round($frames.frame_ms.p50,2); P95ms=[math]::Round($frames.frame_ms.p95,2)
    P99ms=[math]::Round($frames.frame_ms.p99,2); Report=(Join-Path $measureDir 'summary.json')}
