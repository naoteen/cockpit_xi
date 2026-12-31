param([string]$Godot=$env:GODOT4)
$ErrorActionPreference='Stop'
if (!$Godot) { $Godot=(Resolve-Path "$PSScriptRoot\..\software\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe").Path }
$out=Join-Path $PSScriptRoot ("runs\M48-"+(Get-Date -Format yyyyMMdd-HHmmss-fff))
New-Item -ItemType Directory $out | Out-Null
Write-Output $out
$env:APPDATA=$out
$env:LOCALAPPDATA=$out
$env:SFS_REPORT=$out
$project=Join-Path $PSScriptRoot app
if (!(Test-Path "$project\.godot\imported")) {
    & $Godot --headless --path $project --import *> "$out\import.txt"
    if ($LASTEXITCODE -or (Select-String 'ERROR:' "$out\import.txt" -Quiet)) {throw 'Import failed'}
}
function Invoke-FlightCase([string]$Name,[string]$Test,[int]$Rate,[string[]]$Flags) {
    $log="$out\$Name.txt"
    & $Godot --headless --path $project --fixed-fps $Rate --quit-after 40000 --script "res://tests/$Test.gd" -- --test @Flags *> $log
    $expected=if ($Test -eq 'm4_preview') {'M4 PREVIEW true'} else {'MK2 FAILURES 0'}
    if ($LASTEXITCODE -or (Select-String 'ERROR:|^FAIL ' $log -Quiet) -or !(Select-String $expected $log -Quiet)) {throw "Check $log"}
    Write-Output "PASS $Name"
}
Invoke-FlightCase reference m47_compare 60 @('--m48','-1','6')
foreach ($phase in 0..5) {
    Invoke-FlightCase "p$phase" m47_compare 60 @('--m48',"$phase",'6')
    if ($phase -ge 3) {
        Invoke-FlightCase "p$phase-thigh" m47_compare 60 @('--m48',"$phase",'--thigh','6')
    }
}
Invoke-FlightCase axes m48_axes 15 @('6')
foreach ($axis in 'shin','thigh') {
    $flags=@('--m48','--cone')
    if ($axis -eq 'thigh') {$flags+='--thigh'}
    Invoke-FlightCase "preview-$axis" m4_preview 60 ($flags+@('--check','--chase','--slow'))
    Invoke-FlightCase "trial-$axis" m4_trial 15 $flags
}
Invoke-FlightCase m5_compare m5_compare 60 @()
