param(
    [Parameter(Mandatory)][string]$Godot,
    [string[]]$Suites = @('night04_zoom','night04_strip','night04_presentation','night04_stickers'),
    [switch]$Capture
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$editor = (Resolve-Path $Godot).Path
$scratch = Join-Path $repo 'build/qa-night04'
$out = Join-Path $repo 'build/night04'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
function Check-Space {
    if ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($repo)).AvailableFreeSpace -lt 15GB) { throw 'Disk below 15 GiB' }
}
Check-Space
[IO.Directory]::CreateDirectory($out) | Out-Null
[IO.Directory]::CreateDirectory($scratch) | Out-Null
[IO.File]::WriteAllText((Join-Path $out 'scratch-path.txt'),$scratch)
foreach ($name in 'audio','game','levels','scenes','ui','tests','project.godot','export_presets.cfg','default_bus_layout.tres') {
    Copy-Item -LiteralPath (Join-Path $repo $name) -Destination $scratch -Recurse -Force
}
$previousData = $env:APPDATA
try {
    $env:APPDATA = Join-Path $scratch 'isolated-profile'
    [IO.Directory]::CreateDirectory($env:APPDATA) | Out-Null
    foreach ($suite in @('import')+$Suites) {
        Check-Space
        if ($suite -notmatch '^[a-z0-9_]+$') { throw "Invalid suite: $suite" }
        $argsForRun = @('--headless','--path',$scratch)
        if ($suite -eq 'import') { $argsForRun += @('--editor','--import') }
        else {
            if ($Capture) { $argsForRun = @('--path',$scratch,'--rendering-method','gl_compatibility','--audio-driver','Dummy') }
            $argsForRun += @('--script',"res://tests/$suite.gd",'--quit-after','7200')
            if ($Capture) { $argsForRun += @('--','--capture') }
        }
        $log = Join-Path $out "$stamp-$suite.log"
        $output = & $editor @argsForRun 2>&1
        $exitCode = $LASTEXITCODE
        $output | Set-Content -LiteralPath $log
        if ($exitCode -ne 0 -or $output -match 'SCRIPT ERROR|^ERROR:') { throw "Failed $suite. See $log" }
        if ($suite -like 'night04_*' -and !($output -match 'Night04 .*: [1-9][0-9]* checks, 0 failures')) { throw "Missing assertions: $log" }
        $output | Select-Object -Last 2
    }
} finally { $env:APPDATA = $previousData }
