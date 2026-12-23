$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$project = Join-Path $root 'apps\cockpit_mk1'
$local = Join-Path $root 'tools.local.json'
if (!(Test-Path -LiteralPath $local)) { throw 'Run tools\Setup.ps1 first.' }
$tools = Get-Content -LiteralPath $local -Encoding UTF8 -Raw | ConvertFrom-Json
$logs = Join-Path $root 'runs'
New-Item -ItemType Directory -Path $logs -Force | Out-Null

# Use the existing binaries in an isolated editor cache only on a restricted PC.
if ($tools.isolated_editor) {
    $isolated = Join-Path $logs 'editor'
    New-Item -ItemType Directory -Path $isolated -Force | Out-Null
    $exe = $tools.godot -replace '_console\.exe$', '.exe'
    foreach ($binary in @($exe, $tools.godot) | Select-Object -Unique) {
        $copy = Join-Path $isolated (Split-Path -Leaf $binary)
        if (!(Test-Path $copy) -or (Get-Item $binary).LastWriteTime -ne (Get-Item $copy).LastWriteTime) {
            Copy-Item -LiteralPath $binary -Destination $copy
        }
    }
    if (!(Test-Path "$isolated\_sc_")) { New-Item -ItemType File -Path "$isolated\_sc_" | Out-Null }
    $tools.godot = Join-Path $isolated (Split-Path -Leaf $tools.godot)
}

function Invoke-MkGodot([string]$Label, [string[]]$Flags) {
    $log = Join-Path $logs "$Label.log"
    if (!(Test-Path -LiteralPath $tools.godot -PathType Leaf)) { throw 'Check godot in tools.local.json' }
    $transcript = Join-Path $logs "$Label-console.log"
    $capture = $Label -in @('smoke','tests','pack-smoke')
    if ($capture) {
        & $tools.godot --path $project --log-file $log @Flags 2>&1 | Tee-Object -FilePath $transcript
    } else {
        & $tools.godot --path $project --log-file $log @Flags
    }
    if ($LASTEXITCODE -ne 0) { throw "Godot $Label failed ($LASTEXITCODE). See $log" }
    if (!(Test-Path -LiteralPath $log)) { throw "Missing log: $log" }
    $lines = @(Get-Content -LiteralPath $log -Encoding UTF8)
    if ($capture) {
        # Some cleanup errors appear after the engine has closed its own log.
        $lines += @(Get-Content -LiteralPath $transcript)
    }
    for ($n=0; $n -lt $lines.Count; $n++) {
        if ($lines[$n] -notmatch 'SCRIPT ERROR:|^ERROR:|Parse Error:') { continue }
        # Restricted editor only. Keep diagnostics in the log. Never waive game errors.
        if ($tools.isolated_editor -and $Label -in @('import','export') -and $n+1 -lt $lines.Count -and
            $lines[$n+1] -match 'at: (get_filesystem_type \(drivers/windows/dir_access_windows|_get_and_create_snapshot_storage_dir \(modules/objectdb_profiler|add_image \(scene/gui/rich_text_label)') {
            Write-Warning "Restricted editor diagnostic: $($lines[$n+1])"
            continue
        }
        if ($tools.isolated_editor -and $lines[$n] -eq "ERROR: Can't create shader cache folder, no shader caching will happen: user://") {
            Write-Warning 'Shader cache is unavailable in the isolated environment.'
            continue
        }
        throw "Check $log (line $($n+1))"
    }
}
function Import-MkAssets {
    Invoke-MkGodot 'import' @('--headless','--import')
}
