param([switch]$Mk2,[switch]$Editor,[switch]$Smoke,[switch]$Chase,[switch]$HD,[ValidateSet('day','night','down','left','landing','fault','facility','rear','up','bank','dusk','ground','ir','jam','ack','off','systems','train','display','land','tower','loft','beam','coast','headland','ridge','offshore','audio','mk2')][string]$Preview,[switch]$Sound,[switch]$Dusk,[switch]$LegacyArt,[ValidateSet('none','pump','supply','sensor','gear','right','thrust','detach','blind')][string]$Fault='none')
. "$PSScriptRoot\Common.ps1"
if ($Editor) { Invoke-MkGodot 'editor' @('--editor'); return }
if (!(Test-Path (Join-Path $project '.godot\imported'))) { Import-MkAssets }
$flags = @('--rendering-method','gl_compatibility','--',"--fixture=$Fault")
if ($Smoke) { $flags = @('--headless','--fixed-fps','60','--quit-after','150') + $flags }
if ($Preview) {
    $env:TERN_REVISION = "$(git -C $root rev-parse HEAD) + worktree"
}
if ($Preview -eq 'mk2') {
    Invoke-MkGodot 'mk2-demo' @('--script','res://tests/mk2_view.gd','--','--test','--hd')
    return
}
if ($Mk2 -and $Preview) { throw 'Use -Mk2 alone for the flight scene. -Preview selects the original Mk.I previews.' }
if ($Mk2) { $flags = @('res://scenes/mk2.tscn') + $flags }
if ($Preview -eq 'audio') {
    $flags = @('res://scenes/audio_preview.tscn') + $flags
} elseif ($Preview) {
    $flags = @('res://scenes/hud_preview.tscn') + $flags + "--preset=$Preview"
}
if ($Dusk -and $Preview) { $flags += '--dusk' }
if ($Sound) { $flags += '--sound' }
if ($LegacyArt) { $flags += '--art=legacy' }
if ($Chase) { $flags += '--chase' }
if ($HD) { $flags += '--hd' }
Invoke-MkGodot 'flight' $flags
