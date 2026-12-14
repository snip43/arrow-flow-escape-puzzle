# Run with Windows PowerShell or pwsh. Only test scripts and fixtures are staged.
[CmdletBinding()]
param([switch]$Capture)
$ErrorActionPreference = 'Stop'
$project = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$runtime = Join-Path $project 'build\stage2\runtime'
$editor = Join-Path $project 'build\fix1\editor\Godot_v4.3-stable_win64_console.exe'
$output = Join-Path $project 'build\stage2k-1'
function Assert-PilotPath([string]$Path) {
    $cursor = [IO.Path]::GetFullPath($Path)
    while ($cursor -ne $project) {
        if (!$cursor.StartsWith($project + '\',[StringComparison]::OrdinalIgnoreCase)) { throw "Outside project: $cursor" }
        if ((Test-Path -LiteralPath $cursor) -and ((Get-Item -LiteralPath $cursor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Reparse point: $cursor"
        }
        $cursor = Split-Path -Parent $cursor
    }
}
function Get-PilotHash([string]$Path) {
    (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
}
foreach ($path in @($runtime,$editor,$output)) { Assert-PilotPath $path }
if (!(Test-Path -LiteralPath "$runtime\.godot\imported") -or !(Test-Path -LiteralPath $editor)) { throw 'Expected imported Godot 4.3 desktop runtime' }
if ([IO.DriveInfo]::new('C').AvailableFreeSpace -lt 5.3GB) { throw 'Insufficient disk space' }
$tracked = git -C $project ls-files -- game levels scenes ui project.godot
if ($LASTEXITCODE -or !$tracked) { throw 'Cannot enumerate project files' }
foreach ($name in $tracked) {
    if ((Get-PilotHash "$project\$name") -ne (Get-PilotHash "$runtime\$name")) { throw "Runtime mismatch: $name" }
}
New-Item -ItemType Directory -Force -Path $output | Out-Null
$created = @{}
$dirs = @()
$override = Join-Path $runtime 'override.cfg'
$overrideHash = $null
$previous = $env:APPDATA
$oldOutput = $env:PILOT_OUT
try {
    # Isolated APPDATA does not carry the editor shader cache. Scope to this preview only.
    Assert-PilotPath $override
    if (Test-Path -LiteralPath $override) { throw 'Existing runtime override, leaving it intact' }
    "[rendering]`nshader_compiler/shader_cache/enabled=false" | Set-Content -Encoding ASCII -LiteralPath $override
    $overrideHash = Get-PilotHash $override
    $env:APPDATA = $output
    $env:PILOT_OUT = $output
    foreach ($dir in @('tests\stage2k1','tests\fixtures\stage2k1')) {
        $dest = Join-Path $runtime $dir
        Assert-PilotPath $dest
        if (!(Test-Path -LiteralPath $dest)) {
            New-Item -ItemType Directory -Path $dest | Out-Null
            $dirs += $dest
        }
        $pattern = if ($dir -like '*fixtures*') { '*.json' } else { '*.gd' }
        foreach ($file in Get-ChildItem -LiteralPath "$project\$dir" -File -Filter $pattern) {
            $target = Join-Path $dest $file.Name
            Assert-PilotPath $target
            if (!(Test-Path -LiteralPath $target)) {
                Copy-Item -LiteralPath $file.FullName -Destination $target
                $created[$target] = $file.FullName
            }
            if ((Get-PilotHash $file.FullName) -ne (Get-PilotHash $target)) { throw "Test copy mismatch: $target" }
        }
    }
    $opts = @('--path',$runtime,'--resolution','1160x860','--max-fps','60','--audio-driver','Dummy','--script','res://tests/stage2k1/preview.gd')
    if ($Capture) {
        $opts += @('--quit-after','1200','--log-file',"$output\preview-final.log",'--','capture')
    } else {
        $opts += @('--log-file',"$output\viewer.log")
    }
    & $editor @opts
    if ($LASTEXITCODE) { throw "Preview failed: $LASTEXITCODE" }
    if ($Capture) {
        $log = Get-Content -LiteralPath "$output\preview-final.log" -Raw
        if ($log -notmatch 'PREVIEW OK 9 pairs' -or $log -match 'ERROR:|WARNING:') { throw 'Review preview-final.log' }
    }
} finally {
    $env:APPDATA = $previous
    $env:PILOT_OUT = $oldOutput
    if ($overrideHash) {
        Assert-PilotPath $override
        if ((Get-PilotHash $override) -eq $overrideHash) { Remove-Item -LiteralPath $override }
    }
    foreach ($target in $created.Keys) {
        Assert-PilotPath $target
        if ((Get-PilotHash $target) -eq (Get-PilotHash $created[$target])) { Remove-Item -LiteralPath $target }
    }
    foreach ($dir in $dirs) {
        Assert-PilotPath $dir
        if (!(Get-ChildItem -LiteralPath $dir -Force)) { Remove-Item -LiteralPath $dir }
    }
}
