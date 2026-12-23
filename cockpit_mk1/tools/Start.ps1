param([switch]$Editor,[switch]$Smoke,[switch]$Chase,[switch]$HD,[ValidateSet('day','night','down','left','landing','fault','facility','rear','up')][string]$Preview,[switch]$LegacyArt,[ValidateSet('none','pump','supply','sensor','gear')][string]$Fault='none')
. "$PSScriptRoot\Common.ps1"
if ($Editor) { Invoke-MkGodot 'editor' @('--editor'); return }
if (!(Test-Path (Join-Path $project '.godot\imported'))) { Import-MkAssets }
$flags = @('--rendering-method','gl_compatibility','--',"--fixture=$Fault")
if ($Smoke) { $flags = @('--headless','--fixed-fps','60','--quit-after','150') + $flags }
if ($Preview) {
    $flags = @('res://scenes/hud_preview.tscn') + $flags + "--preset=$Preview"
}
if ($LegacyArt) { $flags += '--art=legacy' }
if ($Chase) { $flags += '--chase' }
if ($HD) { $flags += '--hd' }
Invoke-MkGodot 'flight' $flags
