param([switch]$PackOnly)
. "$PSScriptRoot\Common.ps1"
Import-MkAssets
$out = Join-Path $root 'build'
New-Item -ItemType Directory -Path $out -Force | Out-Null
$mode = '--export-release'
$dest = Join-Path $out 'Tern.exe'
if ($PackOnly) {
    $mode = '--export-pack'
    $dest = Join-Path $out 'Tern.pck'
}
Invoke-MkGodot 'export' @('--headless',$mode,'Windows Desktop',$dest)
if (!(Test-Path -LiteralPath $dest)) { throw "Export missing: $dest" }
if ($PackOnly) {
    Invoke-MkGodot 'pack-smoke' @('--headless','--main-pack',$dest,'--fixed-fps','60','--quit-after','60','--','--test','--chase')
    if (!(Select-String -LiteralPath "$logs\pack-smoke.log" -SimpleMatch 'TERN ready' -Quiet)) { throw 'Pack failed to start.' }
}
Write-Host $dest
