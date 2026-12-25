param(
    [ValidateSet('duel','swap','mixed','kings','promotion','budget','neutral','fixed','rotate','legacy20','formula20','example24','continent','regional2','regional3','regional4')]
    [string]$Mode='mixed',
    [string]$Profile='',
    [ValidateRange(1,100000)]
    [int]$Rounds=4,
    [int]$Seed=20261225,
    [ValidateRange(1,12)]
    [int]$Jobs=3,
    [ValidateRange(1,1000)]
    [int]$Cap=150,
    [string]$Run='',
    [switch]$Compare,
    [string]$Godot='',
    [string]$Python=''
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
if (-not $Profile) {
    $Profile=(Get-Content -Raw -Encoding UTF8 -LiteralPath (Join-Path $PSScriptRoot 'game/data/active.json') | ConvertFrom-Json).profile
}
if (-not $Run) { $Run="local_$(Get-Date -Format 'yyyyMMdd_HHmmss')_$Mode" }
if ($Run -notmatch '^[\p{L}\d_-]+$' -or $Profile -notmatch '^[A-Za-z][A-Za-z0-9_]*$') {
    throw 'Use letters, digits or underscores for the experiment and profile.'
}
if ($Mode -in 'legacy20','formula20','example24','continent','regional2','regional3','regional4') {
    if (-not $PSBoundParameters.ContainsKey('Cap')) { $Cap=100 }
    if (-not $PSBoundParameters.ContainsKey('Rounds')) { $Rounds=12 }
}
$profiles=@($Profile)
if ($Compare -and $Profile -ne 'original') { $profiles=@('original',$Profile) }
$runs=@()
foreach ($s in $profiles) {
    $name=$Run+'_'+$s
    $runs+=$name
    & $Python -X utf8 -u (Join-Path $PSScriptRoot 'tools/run_balance.py') $name $Mode --profile $s --rounds $Rounds --jobs $Jobs --seed $Seed --cap $Cap --godot $Godot
    if ($LASTEXITCODE -ne 0) {throw "Run $name failed. Check bench/$name/."}
}
& $Python -X utf8 (Join-Path $PSScriptRoot 'tools/balance_stats.py') @runs
if ($LASTEXITCODE -ne 0) {throw 'Statistical summary failed.'}
if ($Mode -in 'fixed','rotate','legacy20','formula20','example24','continent','regional2','regional3','regional4') {
    & $Python -X utf8 (Join-Path $PSScriptRoot 'tools/war_audit.py') @runs
    if ($LASTEXITCODE -ne 0) {throw 'Campaign audit failed.'}
}
if ($Mode -in 'legacy20','formula20','example24','continent','regional2','regional3','regional4') {
    $audit=if ($Mode.StartsWith('regional')) { 'tools/regional_audit.py' } else { 'tools/continent_audit.py' }
    $json=& $Python -X utf8 (Join-Path $PSScriptRoot $audit) @runs
    if ($LASTEXITCODE -ne 0) {throw 'Map or campaign pair verification failed.'}
    $file=if ($runs.Count -eq 2) { 'paired_map_audit.json' } else { 'map_audit.json' }
    $report=Join-Path $PSScriptRoot "bench/$($runs[-1])/$file"
    Set-Content -LiteralPath $report -Value $json -Encoding utf8
    Write-Host "Map-level statistics $report"
}
