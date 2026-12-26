@echo off
setlocal
pushd "%~dp0"
set "MK2_REPORT="
set "TERN_MK2_RUN=%~1"
powershell.exe -NoProfile -Command "$ErrorActionPreference='Stop'; $tool=Get-Content -LiteralPath 'tools.local.json' -Encoding UTF8 -Raw | ConvertFrom-Json; $app=$tool.godot.Replace('_console.exe','.exe'); if ($env:TERN_MK2_RUN -eq 'demo') { & $app --path apps/cockpit_mk1 --script res://tests/mk2_view.gd -- --test --hd } elseif ($env:TERN_MK2_RUN -eq 'smoke') { & $tool.godot --path apps/cockpit_mk1 --headless --quit-after 40 res://scenes/mk2.tscn -- --test; exit $LASTEXITCODE } else { & $app --path apps/cockpit_mk1 res://scenes/mk2.tscn -- --hd }"
set "RESULT=%ERRORLEVEL%"
popd
exit /b %RESULT%
