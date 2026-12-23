param([switch]$SkipImport)
. "$PSScriptRoot\Common.ps1"
if (!$SkipImport) { Import-MkAssets }
Invoke-MkGodot 'smoke' @('--headless','--fixed-fps','60','--quit-after','120','--','--test')
if (!(Select-String -LiteralPath "$logs\smoke.log" -SimpleMatch 'TERN ready' -Quiet)) { throw 'Game failed to start.' }
Invoke-MkGodot 'tests' @('--headless','--fixed-fps','60','--quit-after','12000','--script','res://tests/run_tests.gd','--','--test')
if (!(Select-String -LiteralPath "$logs\tests.log" -Pattern 'TESTS PASSED:' -Quiet)) { throw 'Missing test completion marker.' }
