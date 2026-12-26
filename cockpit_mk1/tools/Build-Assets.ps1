param([switch]$FacilityOnly,[switch]$Mk2)
. "$PSScriptRoot\Common.ps1"
if ($Mk2) {
    & $tools.blender --background --factory-startup --python-exit-code 1 --python "$PSScriptRoot\mk2_airframe.py"
    if ($LASTEXITCODE) { throw 'Mk.II GLB generation failed.' }
    Import-MkAssets
    Invoke-MkGodot 'mk2-assets' @('--headless','--script','res://tests/mk2_assets.gd','--','--test')
    return
}
if (!$tools.python -or !(Test-Path -LiteralPath $tools.python -PathType Leaf)) { throw 'Set python in tools.local.json' }
& $tools.python -B "$PSScriptRoot\facility_surfaces.py"
if ($LASTEXITCODE -ne 0) { throw 'Facility material generation failed.' }
if ($FacilityOnly) { Import-MkAssets; return }
foreach ($key in @('blender','python')) {
    if (!$tools.$key -or !(Test-Path -LiteralPath $tools.$key -PathType Leaf)) { throw "Set $key in tools.local.json" }
}
& $tools.blender --background --factory-startup --python-exit-code 1 --python "$PSScriptRoot\airframe.py"
if ($LASTEXITCODE -ne 0) { throw 'GLB generation failed.' }
& $tools.python -B "$PSScriptRoot\sounds.py"
if ($LASTEXITCODE -ne 0) { throw 'Audio generation failed.' }
Import-MkAssets

