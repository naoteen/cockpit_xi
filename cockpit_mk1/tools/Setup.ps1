param([string]$Godot, [string]$Blender, [string]$Python, [switch]$IsolatedEditor, [switch]$Force)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$target = Join-Path $root 'tools.local.json'
if ((Test-Path -LiteralPath $target) -and !$Force) { throw 'tools.local.json exists. Use -Force to replace it.' }

function Find-LocalTool([string]$Given, [array]$Candidates, [string]$Name) {
    if ($Given) { return (Get-Item -LiteralPath $Given -ErrorAction Stop).FullName }
    foreach ($pattern in $Candidates) {
        $match = Get-ChildItem -Path $pattern -File -ErrorAction SilentlyContinue |
            Sort-Object FullName -Descending | Select-Object -First 1
        if ($match) { return $match.FullName }
    }
    $found = Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($found) { return $found.Source }
    return ''
}

$g = Find-LocalTool $Godot @("$root\..\Godot*\Godot*console.exe", "$root\Godot*\Godot*console.exe", 'C:\Godot*\Godot*console.exe','C:\Godot*console.exe') 'godot.exe'
$b = Find-LocalTool $Blender @("$env:ProgramFiles\Blender Foundation\Blender *\blender.exe") 'blender.exe'
$p = Find-LocalTool $Python @() 'python.exe'
if (!$Python -and $p -like '*\Microsoft\WindowsApps\python.exe') { $p = '' }
if (!$p -and $b) { $p = Find-LocalTool '' @("$(Split-Path -Parent $b)\*\python\bin\python.exe") 'py.exe' }
if (!$g) { throw 'Specify -Godot with the path to Godot 4.8 (prefer the console executable).' }
$version = & $g --version
if ($LASTEXITCODE -ne 0 -or "$version" -notmatch '^4\.8\.') { throw "Expected Godot 4.8, got $version" }
if ($p) {
    try {
        & $p -B -c "import sys; print(sys.version); assert sys.version_info >= (3, 11)"
        if ($LASTEXITCODE -ne 0) { throw 'Expected Python 3.11+' }
    } catch {
        if ($Python) { throw }
        Write-Warning 'Python unavailable. Only needed to regenerate audio.'
        $p = ''
    }
}
if ($b) { & $b --version | Select-Object -First 1 }
[ordered]@{godot=$g; blender=$b; python=$p; isolated_editor=[bool]$IsolatedEditor} | ConvertTo-Json | Set-Content -LiteralPath $target -Encoding UTF8
Write-Host "Godot $version / wrote $target"
