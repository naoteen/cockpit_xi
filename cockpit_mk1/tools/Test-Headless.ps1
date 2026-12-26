param([switch]$SkipImport)
. "$PSScriptRoot\Common.ps1"
if (!$SkipImport) { Import-MkAssets }
Invoke-MkGodot 'smoke' @('--headless','--fixed-fps','60','--quit-after','120','--','--test')
if (!(Select-String -LiteralPath "$logs\smoke.log" -SimpleMatch 'TERN ready' -Quiet)) { throw 'Game failed to start.' }
Invoke-MkGodot 'tests' @('--headless','--fixed-fps','60','--quit-after','12000','--script','res://tests/run_tests.gd','--','--test')
Invoke-MkGodot 'beam' @('--headless','--fixed-fps','60','--quit-after','2300','--script','res://tests/beam_check.gd','--','--test','--preset=beam','--dusk','--sound')
if (!(Select-String -LiteralPath "$logs\beam.log" -Pattern 'BEAM FAILURES 0' -Quiet)) { throw 'Missing beam test completion marker.' }
Invoke-MkGodot 'coast' @('--headless','--fixed-fps','60','--quit-after','150','--script','res://tests/coast_check.gd','--','--test','--preset=coast')
if (!(Select-String -LiteralPath "$logs\coast.log" -Pattern 'Coast samples .* PASS true' -Quiet)) { throw 'Missing coast test completion marker.' }
if (!(Select-String -LiteralPath "$logs\tests.log" -Pattern 'TESTS PASSED:' -Quiet)) { throw 'Missing test completion marker.' }
