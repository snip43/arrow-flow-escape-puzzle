param([Parameter(Mandatory)][string]$GodotConsole,[Parameter(Mandatory)][string]$Proof,[Parameter(Mandatory)][string]$Output,[string]$CurrentProject)
$ErrorActionPreference='Stop'
$root=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if (!$CurrentProject) { $CurrentProject=$root }
$editor=(Resolve-Path $GodotConsole).Path
$proofDir=(Resolve-Path $Proof).Path
$out=(New-Item -ItemType Directory -Path $Output).FullName
if ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($out)).AvailableFreeSpace -lt 15GB){throw 'Disk threshold'}
$old=Join-Path $out 'b1'
git -C $root archive -o "$out/b1.zip" d699a5574cfc8c162492a71c107089b3eeebb634 audio game levels scenes tests ui project.godot default_bus_layout.tres
if($LASTEXITCODE){throw 'Could not extract B1'}
Expand-Archive -LiteralPath "$out/b1.zip" -DestinationPath $old
Copy-Item -LiteralPath "$PSScriptRoot/classic_downgrade_reader.gd" -Destination "$old/tests"
$evidence=Get-Content -LiteralPath "$proofDir/results.json" -Raw | ConvertFrom-Json
$case=$evidence | Where-Object {$_.mode -eq 'last' -and $_.item -eq 'eraser' -and $_.boundary -eq 'renamed'}
if($null -eq $case -or $case.first.failures -ne 0){throw 'Missing committed terminal eraser proof'}
foreach($slot in 'save_a.json','save_b.json'){
    $src="$proofDir/last-eraser-renamed/read-$($case.first.pid)-$slot"
    if((Get-FileHash $src).Hash -ne $case.first.slots.$slot){throw 'Proof hash mismatch'}
    Copy-Item -LiteralPath $src -Destination "$out/$slot"
}
$previous=$env:APPDATA
try{
    $env:APPDATA=(New-Item -Type Directory -Path "$out/data").FullName
    $profile='af_test_'+[guid]::NewGuid().ToString('N')
    & $editor --headless --editor --path $old --import *> "$out/import.log"
    if($LASTEXITCODE){throw 'Could not import B1'}
    foreach($phase in 'install','old','read'){
        $project=if($phase -eq 'old'){$old}else{$CurrentProject}
        & $editor --headless --path $project --script res://tests/classic_downgrade_reader.gd -- $profile $phase $out *> "$out/$phase.log"
        if($LASTEXITCODE){throw "Downgrade failed at $phase"}
    }
    Get-Content "$out/old.log"
}finally{$env:APPDATA=$previous}
