param([switch]$Baseline,[switch]$Strict,[string]$Godot=$env:GODOT4)
$ErrorActionPreference='Stop'
if (!$Godot) { $Godot=(Resolve-Path "$PSScriptRoot\..\software\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe").Path }
$project=Join-Path $PSScriptRoot app
$stage=if ($Baseline) {'M0'} else {'M5'}
function Get-FlightDigest([string]$Path) {
    $sha=[System.Security.Cryptography.SHA256]::Create()
    try {return [BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes($Path))).Replace('-','').ToLowerInvariant()}
    finally {$sha.Dispose()}
}
$out=Join-Path $PSScriptRoot ("runs\"+$stage+"-"+(Get-Date -Format yyyyMMdd-HHmmss-fff))
New-Item -ItemType Directory $out | Out-Null
Write-Output $out
# Run in an isolated user directory. Never update the reference archive.
$env:APPDATA=$out
$env:LOCALAPPDATA=$out
$env:SFS_REPORT=$out
Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::ExtractToDirectory("$PSScriptRoot\baseline\flight.zip","$out\reference")
if ($Baseline) {
    # Rebuild only the inherited subset into a new folder, never over the working app.
    $copy=Join-Path $out app
    [System.IO.Compression.ZipFile]::ExtractToDirectory("$PSScriptRoot\baseline\m0-originals.zip",$copy)
    $manifest=Get-Content "$PSScriptRoot\baseline\sha256.json" -Raw | ConvertFrom-Json
    foreach ($entry in $manifest.PSObject.Properties) {
        $dest=Join-Path $copy $entry.Name
        if (!(Test-Path -LiteralPath $dest)) {
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
            [IO.File]::Copy((Join-Path $project $entry.Name),$dest)
        }
        if ((Get-FlightDigest $dest) -ne $entry.Value) {throw "Baseline drift: $dest"}
    }
    $project=$copy
}
& $Godot --headless --path $project --import *> "$out\import.txt"
if ($LASTEXITCODE -or (Select-String 'ERROR:' "$out\import.txt" -Quiet)) {throw 'Import failed'}
$cases=@('ms_brake','sfs_jump','sfs_turn','sfs_runway','hot_check','sfs_input','sfs_view','sfs_jumpview','sfs_stand','sfs_penetration','sfs_envelope','sfs_dock','sfs_alignment','sfs_balance','sfs_support')
if (!$Baseline) {$cases+=@('trial_check','trial_pilot-ms','trial_pilot-sfs','trial_pilot-experimental','m2_compare','m2_ports','m2_stand','m2_support','m2_penetration','m2_envelope',
    'm25_descent','m3_rig','m2_compare-all','m2_stand-all','m2_support-all','m2_penetration-all',
    'm3_pilot-all','m3_pilot-ref03','m3_pilot-m2403','m3_pilot-all03','m4_compare-0','m4_compare-1','m4_compare-2','m4_compare-3','m4_compare-4','m4_compare-5','m4_compare-6','m4_preview','m4_preview-side','m4_preview-diagonal','m4_trial','m5_compare','m5_encounter')}
$known=0
foreach ($case in $cases) {
    $log="$out\$case.txt"
    $flags=@('--test')
    if ($case -eq 'hot_check') {$flags+='--pair'}
    if ($case -eq 'sfs_dock') {$flags+='--dock'}
    $test=$case.Split('-')[0]
    $fps=60
    if ($case -like '*-all*') {$flags+=@('--surface','--waist','--ankle','--vector')}
    if ($test -eq 'm4_compare') {$flags+=$case.Split('-')[1]}
    if ($test -eq 'm4_preview') {
        $flags+=@('--check','--chase','--slow')
        if ($case -like '*-*') {$flags+=('--'+$case.Split('-')[1])}
    }
    if ($test -in 'm4_trial','m5_encounter') {$fps=15}
    if ($test -eq 'm3_pilot') {
        $fps=15
        if ($case -like '*03') {$flags+='--align'}
        if ($case -like '*ref03') {$flags+='--ref'}
    }
    if ($test -eq 'trial_pilot') {
        $flags+=('--'+$case.Split('-')[1])
        if ($case -eq 'trial_pilot-experimental') {$flags+='--ms'}
        $fps=15
    }
    & $Godot --headless --path $project --fixed-fps $fps --quit-after 26000 --script "res://tests/$test.gd" -- @flags *> $log
    if ($case -eq 'sfs_envelope' -and $LASTEXITCODE -eq 1 -and
        !(Compare-Object (Get-Content "$PSScriptRoot\baseline\envelope.txt") (Get-Content $log))) {
        Write-Warning 'KNOWN FAIL: held launch cuts off / second press ascending (identical to Mk.1)'
        $known++
        continue
    }
    if (($case -like 'trial_*' -or $case -like 'm2*' -or $case -like 'm3_*') -and !(Select-String 'MK2 FAILURES 0' $log -Quiet)) {throw "Incomplete $log"}
    if ($LASTEXITCODE -or (Select-String 'ERROR:|^FAIL ' $log -Quiet) -or
        ($case -like 'sfs_*' -and !(Select-String 'MK2 FAILURES 0' $log -Quiet))) {throw "Check $log"}
    if ($test -in 'm4_compare','m4_trial','m5_compare','m5_encounter' -and !(Select-String 'MK2 FAILURES 0' $log -Quiet)) {throw "Incomplete $log"}
    if ($case -eq 'm2_compare') {Copy-Item -LiteralPath "$out\compare.json" -Destination "$out\m24.json"}
    Write-Output "PASS $case"
}
# Compare the two successful mobility sorties from this isolated run.
if (!$Baseline) {
    $pair=@(Get-ChildItem "$out\TernMk2\trials\*\result.json" | ForEach-Object {
        Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
    } | Where-Object { $_.mission_id -eq 'TRIAL-02' -and $_.outcome -eq 'SUCCESS' -and !$_.active_features.mechanisms.legs })
    $ref=$pair | Where-Object { $_.active_features.profile -eq 'baseline' }
    $models=@($pair | Where-Object { $_.active_features.profile -eq 'experimental' })
    if ($pair.Count -ne 3 -or $models.Count -ne 2 -or !$ref -or $ref.landings.Count -ne 3) {
        throw 'Missing paired TRIAL-02 landings'
    }
    foreach ($exp in $models) {
    if ($exp.landings.Count -ne 3) {throw "Missing landings $($exp.configuration_id)"}
    for ($i=0; $i -lt 3; $i++) {
        if ($ref.objectives[$i].tick -ne $exp.objectives[$i].tick) {throw "Objective timing drift at $i"}
        foreach ($field in 'contact_s','flare_lead_s','stand_s','level_lead_s','horizontal_mps','sink_mps') {
            $a=$ref.landings[$i].$field
            $b=$exp.landings[$i].$field
            if ($null -eq $a -or $null -eq $b -or [Math]::Abs($a-$b) -ge 0.01) {throw "Landing $i drift in $field"}
        }
    }
    Write-Output "MATCH TRIAL-02 objectives, approach and recovery ($($ref.sim_tick) ticks) $($exp.configuration_id)"
    }
}
foreach ($csv in Get-ChildItem "$out\reference\*.csv") {
    if ((Get-FlightDigest $csv.FullName) -ne (Get-FlightDigest "$out\$($csv.Name)")) {throw "Mismatch $csv"}
    Write-Output "IDENTICAL $($csv.Name)"
}
Write-Output "Known failed suites: $known"
if ($Strict -and $known) {exit 1}
