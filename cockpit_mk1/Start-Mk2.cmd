@echo off
setlocal
if /I "%~1"=="demo" goto demo
if /I "%~1"=="legacy" goto legacy
if /I "%~1"=="legacy-demo" goto legacy
if /I "%~1"=="smoke" goto legacy
call "%~dp0Start-SFS.cmd" heavy
exit /b %ERRORLEVEL%
:demo
call "%~dp0Start-SFS.cmd" jump
exit /b %ERRORLEVEL%
:legacy
pushd "%~dp0"
set "MK2_REPORT="
set "TERN_MK2_RUN=%~1"
powershell.exe -NoProfile -Command "$ErrorActionPreference='Stop'; $tool=Get-Content -LiteralPath 'tools.local.json' -Encoding UTF8 -Raw | ConvertFrom-Json; $app=$tool.godot.Replace('_console.exe','.exe'); if ($env:TERN_MK2_RUN -eq 'legacy-demo') { & $app --path apps/cockpit_mk1 --script res://tests/mk2_view.gd -- --test --hd } elseif ($env:TERN_MK2_RUN -eq 'smoke') { & $tool.godot --path apps/cockpit_mk1 --headless --quit-after 40 res://scenes/heavy.tscn -- --test; exit $LASTEXITCODE } else { & $app --path apps/cockpit_mk1 res://scenes/mk2.tscn -- --hd }"
set "RESULT=%ERRORLEVEL%"
popd
exit /b %RESULT%
