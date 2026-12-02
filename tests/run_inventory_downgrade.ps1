[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$GodotConsole,
    [Parameter(Mandatory)][string]$Output,
    [string]$CurrentProject
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if (!$CurrentProject) { $CurrentProject=$root }
$editor = (Resolve-Path -LiteralPath $GodotConsole).Path
$out = (New-Item -ItemType Directory -Path $Output).FullName
$base = '543301cfc45d86845b73c35631f0cc7bf6548c45'
$project = Join-Path $out 'gate-a'
if ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($out)).AvailableFreeSpace -lt 15GB) { throw 'Disk threshold' }
& git -C $root archive -o "$out/gate-a.zip" $base audio game levels scenes tests ui project.godot default_bus_layout.tres
if ($LASTEXITCODE) { throw 'Could not extract the accepted Gate A source' }
Expand-Archive -LiteralPath "$out/gate-a.zip" -DestinationPath $project
Copy-Item -LiteralPath "$PSScriptRoot/inventory_downgrade_reader.gd" -Destination "$project/tests"
$previousData = $env:APPDATA
$env:APPDATA = (New-Item -Type Directory -Path "$out/data").FullName
$profile = 'af_test_' + [guid]::NewGuid().ToString('N')
function Invoke-Current([string]$phase) {
    & $editor --headless --path $CurrentProject --script res://tests/inventory_process.gd -- $phase $profile buy none $out *> "$out/$phase.log"
    if ($LASTEXITCODE) { throw "Current reader failed at $phase" }
}
try {
    & $editor --headless --editor --path $project --import *> "$out/import.log"
    if ($LASTEXITCODE) { throw 'Gate A import failed' }
    Invoke-Current seed
    Invoke-Current write
    & $editor --headless --path $project --script res://tests/inventory_downgrade_reader.gd -- $profile *> "$out/old.log"
    if ($LASTEXITCODE) { throw 'Gate A wrote to a future profile or missed its warning' }
    Invoke-Current read
    Invoke-Current cleanup
    Get-Content -LiteralPath "$out/old.log"
} finally {
    $env:APPDATA = $previousData
}
