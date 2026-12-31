@echo off
setlocal
cd /d "%~dp0"
if not defined GODOT4 set "GODOT4=%~dp0..\software\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe"
if not exist "%GODOT4%" (
  echo Set GODOT4 to the full path of Godot 4.8 console.exe.
  pause
  exit /b 1
)
if not exist "app\.godot\imported" (
  "%GODOT4%" --headless --path app --import
  if errorlevel 1 goto fail
)
if /I "%~1"=="joints" (
  "%GODOT4%" --path app --script res://tests/m4_preview.gd -- --test --chase --m48
) else if /I "%~1"=="cone" (
  "%GODOT4%" --path app --script res://tests/m4_preview.gd -- --test --chase --cone
) else if /I "%~1"=="jump" (
  "%GODOT4%" --path app --script res://tests/m4_preview.gd -- --test --chase
) else if /I "%~1"=="vr" (
  "%GODOT4%" --path app --xr-mode on -- --vr
) else if /I "%~1"=="ms" (
  "%GODOT4%" --path app res://scenes/heavy.tscn
) else if /I "%~1"=="sfs" (
  "%GODOT4%" --path app res://scenes/sfs.tscn
) else (
  "%GODOT4%" --path app
)
if not errorlevel 1 exit /b 0
:fail
echo Godot failed. See the messages above.
pause
exit /b 1
