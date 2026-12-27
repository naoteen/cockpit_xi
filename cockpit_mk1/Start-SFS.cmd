@echo off
setlocal
pushd "%~dp0"
set "SFS_REPORT="
set "SFS_MODE=%~1"
powershell.exe -NoProfile -Command "$ErrorActionPreference='Stop'; $t=Get-Content tools.local.json -Encoding UTF8 -Raw | ConvertFrom-Json; $app=$t.godot.Replace('_console.exe','.exe'); $mode=$env:SFS_MODE; $a=@('--path','apps/cockpit_mk1'); $o=@('--hd'); $scene='sfs'; $show=''; switch($mode){ 'loaded' {$o+='--loaded'} 'dock' {$o+='--dock'} 'heavy' {$scene='heavy'} 'demo' {$show='view'} 'trip' {$show='trip'} 'fast' {$show='fast'} 'turn' {$show='turn'} 'runway' {$show='runway'} 'vtol' {$show='turn'} 'load-demo' {$show='view';$o+='--loaded'} 'dock-demo' {$show='dock';$o+='--dock'} 'jump' {$show='jumpview'} 'repeat' {$show='jumpview'} 'landing' {$show='jumpview';$o+='--slow'} 'fault' {$o+='--fixture=supply'} 'smoke' {$app=$t.godot;$a+=@('--headless','--quit-after','90');$o+='--test'} }; if($show){$a+=@('--script',('res://tests/sfs_'+$show+'.gd'));$o+='--test'}else{$a+=('res://scenes/'+$scene+'.tscn')};$a+='--';$a+=$o; & $app @a; if($mode -eq 'smoke'){exit $LASTEXITCODE}"
set "RESULT=%ERRORLEVEL%"
popd
exit /b %RESULT%
