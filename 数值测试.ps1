param(
    [ValidateSet('check','load','crowd','monte_carlo','mirror','experiment','war','play','assets','maps','all')]
    [string]$Mode='check',
    [int]$Seed=20261225,
    [int]$Samples=100,
    [ValidateRange(0,3)][int]$Side=0,
    [ValidateRange(1,1000)][int]$Cap=150,
    [string]$Profile='',
    [int]$Rounds=10,
    [string]$Godot=''
)
$ErrorActionPreference='Stop'
if (-not $Godot) {
    $Godot=Join-Path $PSScriptRoot '.work/godot441/Godot_v4.4.1-stable_win64_console.exe'
    if (-not (Test-Path -LiteralPath $Godot)) { $Godot=(Get-Command godot.exe).Source }
}
$game=Join-Path $PSScriptRoot 'game'
$logs=Join-Path $game '.logs'
New-Item -ItemType Directory -Force -Path $logs | Out-Null
$session=Join-Path $logs ("checks/{0:yyyyMMdd_HHmmss_fff}_{1}" -f (Get-Date),$PID)
New-Item -ItemType Directory -Path $session -Force | Out-Null
Write-Host "Logs $session"
$old=$env:APPDATA
$current=(Get-Content -Raw -Encoding UTF8 -LiteralPath (Join-Path $game 'data/active.json') | ConvertFrom-Json).profile
$selected=@('original',$current,$Profile) | Where-Object { $_ } | Select-Object -Unique
function Invoke-LegionCheck([string]$name,[string[]]$extra=@()) {
    $suffix=if ($extra.Count) { '_' + (($extra -join '_') -replace '[^A-Za-z0-9_-]','_') } else { '' }
    $log=Join-Path $session "$name$suffix.log"
    $params=@('--headless','--path',$game,'--log-file',$log,'--quit-after','120','--script',"res://tests/$name.gd")
    if ($extra.Count) { $params+=@('--')+$extra }
    Write-Host "== $name =="
    & $Godot @params
    if ($LASTEXITCODE -ne 0 -or (Select-String -LiteralPath $log -Pattern 'SCRIPT ERROR|^ERROR: (?!Failed to read the root certificate store)')) {
        throw "Failed $name. See $log"
    }
}
try {
    $env:APPDATA=$session
    if ($Mode -in 'check','all') {
        foreach ($name in 'catalog','run','board','growth','world','ai','save','rules','skills','targeting','strategy','transactions') { Invoke-LegionCheck $name }
        Invoke-LegionCheck 'acceptance' @($selected)
        Invoke-LegionCheck 'skill_coverage' (@($selected)+@('--strict'))
        Invoke-LegionCheck 'legion_campaign' @($selected)
        Invoke-LegionCheck 'neutral_edges' @($selected)
        foreach ($preset in $selected) { Invoke-LegionCheck 'formation_integrity' @($preset) }
    }
    if ($Mode -in 'check','maps','all') {
        $mapCount=if ($Mode -eq 'check') { 128 } else { [Math]::Max($Samples,1000) }
        Invoke-LegionCheck 'map_generation' @("--maps=$mapCount")
        foreach ($name in 'continent','continental_ai','save_integrity') {
            if ($Profile) { Invoke-LegionCheck $name @($Profile) } else { Invoke-LegionCheck $name }
        }
        foreach ($preset in $selected) {
            Invoke-LegionCheck 'site_save' @($preset)
            Invoke-LegionCheck 'site_save' @($preset,'--regions')
            Invoke-LegionCheck 'region_saves' @($preset)
            Invoke-LegionCheck 'campaign_transactions' @($preset)
        }
        Invoke-LegionCheck 'regions' @("--maps=$mapCount")
        foreach ($name in 'neutral_sites','region_config','regional_examples','dragon_lair','multifront') { Invoke-LegionCheck $name }
    }
    if ($Mode -in 'crowd','all') {
        if ($Profile) { Invoke-LegionCheck 'crowd' @($Profile) } else { Invoke-LegionCheck 'crowd' }
    }
    if ($Mode -in 'assets','all') {
        foreach ($name in 'model','materials','royal_guard','atlas','map_view','region_view','map_flow','integration','neutral_atlas','ox_wave','ox_impact','field_guide','typography','pointer_input') { Invoke-LegionCheck $name }
    }
    if ($Mode -in 'load','all') {
        if ($Profile) { Invoke-LegionCheck 'load' @($Profile) } else { Invoke-LegionCheck 'load' }
    }
    if ($Mode -in 'monte_carlo','all') { Invoke-LegionCheck 'monte_carlo' @($Samples,$Seed) }
    if ($Mode -in 'mirror','all') { Invoke-LegionCheck 'mirror' @($Rounds,$Seed) }
    if ($Mode -in 'experiment','all') { Invoke-LegionCheck 'mirror' @($Rounds,$Seed,'experiment') }
    if ($Mode -in 'war','all') { Invoke-LegionCheck 'war' }
    if ($Mode -eq 'play') {
        if (-not $Profile) { $Profile=(Get-Content -Raw -Encoding UTF8 -LiteralPath (Join-Path $game 'data/active.json') | ConvertFrom-Json).profile }
        Invoke-LegionCheck 'playthrough' @($Profile,$Side,$Seed,$Cap)
    }
} finally { $env:APPDATA=$old }
