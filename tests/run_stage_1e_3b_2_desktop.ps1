[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$GodotConsole,
    [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9_-]+$')][string]$RunName
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$editor = (Resolve-Path -LiteralPath $GodotConsole).Path
$game = $editor -replace '_console\.exe$', '.exe'
if ($editor -eq $game -or !(Test-Path -LiteralPath $game)) { throw 'Supply the console executable beside the GUI executable.' }
$version = (& $editor --version | Out-String).Trim()
if ($version -ne '4.3.stable.official.77dcf97d8') { throw "Unexpected Godot version $version" }
$resultDir = Join-Path $root "build/migration/$RunName-desktop"
if (Test-Path -LiteralPath $resultDir) { throw "Results already exist at $resultDir" }
$volume = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($root))
function Assert-DiskSpace {
    if ($volume.AvailableFreeSpace -lt 15GB) { throw 'Less than 15 GiB of disk space available.' }
}
Assert-DiskSpace
$isolated = Join-Path $resultDir 'project'
New-Item -ItemType Directory -Path $isolated | Out-Null
foreach ($item in 'game','ui','scenes','levels','audio','tests','project.godot','default_bus_layout.tres','export_presets.cfg') {
    Copy-Item -LiteralPath (Join-Path $root $item) -Destination $isolated -Recurse
}
Push-Location -LiteralPath $isolated
try {
    & $editor --headless --editor --import --path . *> "$resultDir/import.log"
    if ($LASTEXITCODE) { throw 'Godot import failed' }
    foreach ($stage in '1a','1b','1c','1d_1','1d_2','1e_1','1e_2a','1e_2b','1e_2c','1f_1','1e_3a','1e_3b_1','1e_3b_2') {
        Assert-DiskSpace
        $lines = & $editor --headless --path . --script "res://tests/stage_$stage.gd" --quit-after 2600 2>&1
        $lines | Set-Content "$resultDir/$stage.log"
        if ($LASTEXITCODE -or !($lines -match '0 failures') -or $lines -match '^(SCRIPT |USER )?ERROR:') {
            throw "Godot suite $stage failed"
        }
    }
    foreach ($stage in '1e_1','1e_2a','1e_2b') {
        Assert-DiskSpace
        .\tests\run_stage_1e_1_relaunch.ps1 -Godot $editor -Stage $stage *> "$resultDir/relaunch-$stage.log"
        if (!$?) { throw "Relaunch $stage failed" }
    }
    foreach ($kind in 'hint','continue') {
        Assert-DiskSpace
        .\tests\run_stage_1e_2c_crashes.ps1 -Godot $game -Kinds $kind -Results "$resultDir/paid-$kind.json" *> "$resultDir/paid-$kind.log"
        if (!$?) { throw "Forced termination for $kind failed" }
    }
    python -B tests/run_rush_publication.py $game *> "$resultDir/rush-kills.log"
    if ($LASTEXITCODE) { throw 'Rush publication regression failed' }
    & $editor --display-driver headless --audio-driver WASAPI --path . --script res://tests/mix_stage_1e_3a.gd *> "$resultDir/mix.log"
    if ($LASTEXITCODE) { throw 'WASAPI mixer regression failed' }
    $profileName = 'af_test_' + [guid]::NewGuid().ToString('N')
    foreach ($mode in 'write','read') {
        & $editor --headless --path . --script res://tests/stage_1e_3a.gd -- $mode $profileName *> "$resultDir/prefs-$mode.log"
        if ($LASTEXITCODE) { throw "Settings $mode failed" }
    }
    'PASS' | Set-Content "$resultDir/result.txt"
} finally {
    Pop-Location
}
