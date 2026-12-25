param(
    [string]$Python='',
    [string]$Godot='',
    [switch]$CheckOnly
)
$ErrorActionPreference='Stop'
if (-not $Python) {
    $Python=Join-Path $env:USERPROFILE '.cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe'
    if (-not (Test-Path -LiteralPath $Python)) { $Python=(Get-Command python.exe).Source }
}
if (-not $Godot) {
    $Godot=Join-Path $PSScriptRoot '.work/godot441/Godot_v4.4.1-stable_win64_console.exe'
    if (-not (Test-Path -LiteralPath $Godot)) { $Godot=(Get-Command godot.exe).Source }
}
$game=Join-Path $PSScriptRoot 'game'
$logs=Join-Path $game '.logs'
$sync=Join-Path $PSScriptRoot 'tools/sync_models.py'
New-Item -ItemType Directory -Force -Path $logs | Out-Null
$old=$env:APPDATA
try {
    $env:APPDATA=$logs
    if ($CheckOnly) { & $Python -X utf8 $sync --check }
    else { & $Python -X utf8 $sync }
    if ($LASTEXITCODE -ne 0) {throw 'Model sync needs attention.'}
    if (-not $CheckOnly) {
        $log=Join-Path $logs 'model_import.log'
        & $Godot --headless --path $game --import --log-file $log *> (Join-Path $logs 'model_import.stdout')
        if ($LASTEXITCODE -ne 0) { throw "Import failed. See $log" }
    }
    foreach ($name in 'model','materials') {
        $test=Join-Path $logs "${name}_check.log"
        & $Godot --headless --path $game --log-file $test --quit-after 30 --script "res://tests/$name.gd"
        if ($LASTEXITCODE -ne 0 -or (Select-String -LiteralPath $test -Pattern 'SCRIPT ERROR|^ERROR: (?!Failed to read the root certificate store)') -or
            -not (Select-String -LiteralPath $test -SimpleMatch 'validation OK')) {
            throw "Model/animation/material check failed. See $test"
        }
    }
} finally {
    $env:APPDATA=$old
}
