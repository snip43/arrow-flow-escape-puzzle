param(
    [Parameter(Mandatory)][string]$Godot,
    [string]$AndroidSdk,
    [string]$Jdk = $env:JAVA_HOME,
    [string]$Templates = (Join-Path $env:APPDATA 'Godot/export_templates/4.3.stable'),
    [string]$DebugKeystore = (Join-Path $env:USERPROFILE '.android/debug.keystore'),
    [string]$GradleHome,
    [string]$GradleDistribution,
    [ValidateRange(512,1536)][int]$GradleHeapMiB=1536,
    [ValidateRange(1,2)][int]$GradleWorkers=2
)
$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
if (!$AndroidSdk) { $AndroidSdk = $env:ANDROID_HOME }
if (!$AndroidSdk) { $AndroidSdk = $env:ANDROID_SDK_ROOT }
if (!$AndroidSdk) { $AndroidSdk = Join-Path $env:USERPROFILE 'AppData/Local/Android/Sdk' }
if (!$Jdk) { throw 'Set JAVA_HOME or pass -Jdk (JDK 17).' }
function Require-File([string]$file) {
    if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw "Missing required file: $file" }
    (Resolve-Path -LiteralPath $file).Path
}
function Stage-ReadOnlyInput([string]$source,[string]$directory) {
    # The portable editor reads these immutable binaries/archives. A hard link
    # preserves its expected layout without allocating another copy on NTFS.
    $dest = Join-Path $directory (Split-Path $source -Leaf)
    try { New-Item -ItemType HardLink -Path $dest -Target $source -ErrorAction Stop | Out-Null }
    catch { Copy-Item -LiteralPath $source -Destination $dest }
}
$engine = Require-File $Godot
if ($engine -like '*_console.exe') { $engine = Require-File ($engine -replace '_console\.exe$','.exe') }
$console = Require-File ($engine -replace '\.exe$','_console.exe')
$version = & $console --version
if ($LASTEXITCODE -ne 0 -or $version -notmatch '^4\.3\.stable\.') { throw "Godot 4.3 stable required; got $version" }
$adb = Require-File (Join-Path $AndroidSdk 'platform-tools/adb.exe')
$tools = Get-ChildItem (Join-Path $AndroidSdk 'build-tools') -Directory |
    Where-Object { $_.Name -match '^\d+\.\d+\.\d+$' } | Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
if (!$tools) { throw "Android build-tools missing under $AndroidSdk" }
$aapt = Require-File (Join-Path $tools.FullName 'aapt.exe')
$signer = Require-File (Join-Path $tools.FullName 'apksigner.bat')
$java = Require-File (Join-Path $Jdk 'bin/java.exe')
$debugKey = Require-File $DebugKeystore
foreach ($template in 'android_debug.apk','android_release.apk') { $null = Require-File (Join-Path $Templates $template) }

# A portable editor and runtime-only staging project keep the user's editor
# settings, import cache, test scripts and acceptance screenshots out of the APK.
$tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$uniqueName = 'af-export-' + [guid]::NewGuid().ToString('N').Substring(0,16)
$work = Join-Path $tempRoot $uniqueName
$stage = Join-Path $work 'project'
$data = Join-Path $work 'editor_data'
$output = Join-Path $project 'build/android/arrow-flow-debug.apk'
$previousJava = $env:JAVA_HOME
$previousGradle = $env:GRADLE_USER_HOME
try {
    $env:JAVA_HOME = (Resolve-Path $Jdk).Path
    if (!$GradleHome) { $GradleHome = Join-Path $project 'build/gradle-home' }
    $env:GRADLE_USER_HOME = [IO.Path]::GetFullPath($GradleHome)
    $templateDir = Join-Path $data 'export_templates/4.3.stable'
    New-Item -ItemType Directory -Path $stage,$templateDir | Out-Null
    Stage-ReadOnlyInput $engine $work
    Stage-ReadOnlyInput $console $work
    New-Item -ItemType File -Path (Join-Path $work '_sc_') | Out-Null
    foreach ($name in 'android_debug.apk','android_release.apk','android_source.zip') {
        Stage-ReadOnlyInput (Resolve-Path -LiteralPath (Join-Path $Templates $name)).Path $templateDir
    }
    foreach ($name in 'audio','default_bus_layout.tres','game','levels','scenes','ui','project.godot','export_presets.cfg') {
        Copy-Item -LiteralPath (Join-Path $project $name) -Destination $stage -Recurse
    }
    $sourceZip = Require-File (Join-Path $Templates 'android_source.zip')
    if ((Get-FileHash $sourceZip).Hash -ne '492ed16bfca85c03125be370e29670e07b457085fce6e06e9bbbca5edb0b556a') { throw 'Expected the official Godot 4.3 Android source template' }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $android = Join-Path $stage 'android/build'
    [IO.Compression.ZipFile]::ExtractToDirectory($sourceZip, $android)
    # This command only builds the debug variant. The original release AAR is
    # preserved in the verified template ZIP and is unused by assembleDebug.
    $releaseAar = Join-Path $android 'libs/release/godot-lib.template_release.aar'
    if (Test-Path -LiteralPath $releaseAar) { Remove-Item -LiteralPath $releaseAar }
    $intermediates = Join-Path $android 'build'
    [void][IO.Directory]::CreateDirectory($intermediates)
    # Mark only the new empty output directory. Compression is optional and
    # applies to generated intermediates, never to the installed templates.
    & compact.exe /C /I $intermediates | Out-Null
    & (Join-Path $PSScriptRoot 'android/prepare_debug_abis.ps1') -Android $android -Preset (Join-Path $stage 'export_presets.cfg')
    $manifestFile = Join-Path $android 'AndroidManifest.xml'
    [xml]$manifest = Get-Content -Raw -LiteralPath $manifestFile
    $null = $manifest.manifest.application.SetAttribute('enableOnBackInvokedCallback', 'http://schemas.android.com/apk/res/android', 'true')
    # Keep Phoenix's CLEAR_TASK and finishAndRemoveTask outside the game's task.
    $androidNamespace = 'http://schemas.android.com/apk/res/android'
    $phoenix = $manifest.CreateElement('activity')
    $phoenix.SetAttribute('name', $androidNamespace, 'org.godotengine.godot.utils.ProcessPhoenix') | Out-Null
    $phoenix.SetAttribute('taskAffinity', $androidNamespace, 'com.romiqolab.arrowflow.phoenix') | Out-Null
    $manifest.manifest.application.AppendChild($phoenix) | Out-Null
    $relay = $manifest.CreateElement('activity')
    foreach ($attribute in @{
        name='com.godot.game.GodotApp$RestartRelay'; process=':restartRelay'; exported='false';
        excludeFromRecents='true'; taskAffinity='com.romiqolab.arrowflow.restartRelay';
        theme='@android:style/Theme.Translucent.NoTitleBar'
    }.GetEnumerator()) {
        $relay.SetAttribute($attribute.Key, $androidNamespace, $attribute.Value) | Out-Null
    }
    $manifest.manifest.application.AppendChild($relay) | Out-Null
    $manifest.Save($manifestFile)
    [IO.File]::WriteAllText((Join-Path $stage 'android/.build_version'), '4.3.stable')
    New-Item -ItemType File -Force (Join-Path $android '.gdignore') | Out-Null
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'android/GodotApp.java') -Destination (Join-Path $android 'src/com/godot/game/GodotApp.java') -Force
    $drawable = Join-Path $android 'res/drawable'
    $nodpi = Join-Path $android 'res/drawable-nodpi'
    New-Item -ItemType Directory -Path $drawable,$nodpi -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'android/neon_themes.xml') -Destination (Join-Path $android 'res/values/themes.xml') -Force
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'android/studio_launch.xml') -Destination (Join-Path $drawable 'studio_launch.xml')
    # Android masks and normalizes the launch icon. Bake an opaque square so
    # its transparent margins cannot be trimmed from the wide studio wordmark.
    Add-Type -AssemblyName System.Drawing
    $mark = [Drawing.Image]::FromFile((Join-Path $stage 'ui/neon/assets/branding/studio_logo.png'))
    $tile = [Drawing.Bitmap]::new(576,576)
    $brush = [Drawing.Graphics]::FromImage($tile)
    try {
        $brush.Clear([Drawing.Color]::FromArgb(4,10,27))
        $brush.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $width = 352
        $height = [int][Math]::Round($width * $mark.Height / $mark.Width)
        $rect = [Drawing.Rectangle]::new((576-$width)/2,(576-$height)/2,$width,$height)
        $brush.DrawImage($mark,$rect)
        $tile.Save((Join-Path $nodpi 'romiqo_studio.png'),[Drawing.Imaging.ImageFormat]::Png)
    } finally {
        $brush.Dispose()
        $tile.Dispose()
        $mark.Dispose()
    }
    $scriptFile = Join-Path $android 'build.gradle'
    $scriptText = [IO.File]::ReadAllText($scriptFile).Replace("`r`n","`n")
    $debugBlock = "    signingConfigs {`n        debug {"
    if (!$scriptText.Contains($debugBlock)) { throw 'Unexpected template signing configuration' }
    [IO.File]::WriteAllText($scriptFile,$scriptText.Replace($debugBlock,$debugBlock + "`n            enableV1Signing = true`n            enableV2Signing = true`n            enableV3Signing = true"))
    $props = Join-Path $android 'gradle.properties'
    [IO.File]::WriteAllText($props, [IO.File]::ReadAllText($props).Replace('-Xmx4536m',("-Xmx{0}m" -f $GradleHeapMiB)) + "`norg.gradle.workers.max=$GradleWorkers`norg.gradle.daemon=false`n")
    $wrapper = Join-Path $android 'gradle/wrapper/gradle-wrapper.properties'
    $wrapperText = [IO.File]::ReadAllText($wrapper)
    $distributionHash = '38f66cd6eef217b4c35855bb11ea4e9fbc53594ccccb5fb82dfd317ef8c2c5a3'
    if ($GradleDistribution) {
        $zip = Require-File $GradleDistribution
        if ((Get-FileHash $zip).Hash -ne $distributionHash) { throw 'Expected the official Gradle 8.2 bin distribution' }
        $wrapperText = $wrapperText -replace '(?m)^distributionUrl=[^\r\n]+', ('distributionUrl=' + ([uri]$zip).AbsoluteUri)
    }
    [IO.File]::WriteAllText($wrapper,$wrapperText + "`ndistributionSha256Sum=$distributionHash`n")
    $settings = @(
        '[gd_resource type="EditorSettings" format=3]', '[resource]',
        ('export/android/android_sdk_path = "{0}"' -f (Resolve-Path $AndroidSdk).Path.Replace('\','/')),
        ('export/android/java_sdk_path = "{0}"' -f $env:JAVA_HOME.Replace('\','/')),
        ('export/android/debug_keystore = "{0}"' -f $debugKey.Replace('\','/'))
    )
    [IO.File]::WriteAllLines((Join-Path $data 'editor_settings-4.3.tres'),$settings)
    $portable = Join-Path $work (Split-Path $console -Leaf)
    function Invoke-Godot([string[]]$options) {
        $lines = & $portable --headless --path $stage @options 2>&1
        $code = $LASTEXITCODE
        $lines | Where-Object { $_ -notmatch '^ADDING:|apksigner\.bat sign' } | Out-Host
        if ($code -ne 0 -or $lines -match '(?i)(?:SCRIPT ERROR|ERROR):') { throw "Godot failed (exit $code)" }
    }
    Invoke-Godot @('--editor','--import')
    $catalogCheck = Join-Path $stage 'validate_rush_catalog.gd'
    Copy-Item -LiteralPath (Join-Path $project 'tests/validate_rush_catalog.gd') -Destination $catalogCheck
    Invoke-Godot @('--script','res://validate_rush_catalog.gd')
    Remove-Item -LiteralPath $catalogCheck
    $fresh = Join-Path $work 'arrow-flow-debug.apk'
    Invoke-Godot @('--export-debug','Android Debug',$fresh)
    $null = Require-File $fresh
    $badging = & $aapt dump badging $fresh
    if ($LASTEXITCODE -ne 0) { throw 'aapt dump badging failed' }
    $tree = & $aapt dump xmltree $fresh AndroidManifest.xml
    if ($LASTEXITCODE -ne 0 -or !($tree -match 'android:enableOnBackInvokedCallback.*0xffffffff')) { throw 'Android system Back callback missing from APK' }
    $summary = $badging | Where-Object { $_ -match '^(package:|sdkVersion:|targetSdkVersion:|native-code:|launchable-activity:|uses-permission)' }
    $summary | Out-Host
    if (!($summary -match "^package: name='com\.romiqolab\.arrowflow'") -or !($summary -match "^native-code:.*'arm64-v8a'.*'x86_64'")) { throw 'Unexpected package ID or ABI' }
    $permissions = & $aapt dump permissions $fresh
    if ($LASTEXITCODE -ne 0) { throw 'aapt dump permissions failed' }
    $permissions | Out-Host
    $requested = @($permissions | Where-Object { $_ -match '^uses-permission' })
    if ($requested.Count -ne 1 -or $requested[0] -notmatch "^uses-permission: name='android\.permission\.VIBRATE'$") {
        throw 'Android feedback requires exactly the VIBRATE permission.'
    }
    $cert = & $signer verify --verbose --print-certs $fresh
    $code = $LASTEXITCODE
    $cert | Out-Host
    if ($code -ne 0 -or !($cert -match 'certificate SHA-256 digest: 5e7e6b4bc0f4afa01b0260f2e0323f7a6aa2073e366e162b834dc7fa427e3c45')) { throw 'Android update certificate mismatch' }
    if (!($summary -match "^sdkVersion:'21'$") -or !($summary -match "^targetSdkVersion:'34'$")) { throw 'Unexpected Android SDK requirements' }
    foreach ($scheme in 'v1','v2','v3') {
        if (!($cert -match "^Verified using $scheme scheme .*: true")) { throw "Missing signature scheme $scheme" }
    }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead($fresh)
    try {
        $catalog = $archive.GetEntry('assets/levels/data/catalog.json')
        if (!$catalog) { throw 'Runtime catalogue missing from APK' }
        $rush = $archive.GetEntry('assets/levels/data/rush.json')
        if (!$rush) { throw 'Rush catalogue missing from APK' }
        $rushStream = $rush.Open()
        try { $rushHash = (Get-FileHash -InputStream $rushStream).Hash } finally { $rushStream.Dispose() }
        if ($rushHash -ne (Get-FileHash (Join-Path $project 'levels/data/rush.json')).Hash) { throw 'Rush catalogue changed during export' }
        foreach ($folder in 'game','levels','scenes','ui') {
            foreach ($script in Get-ChildItem -LiteralPath (Join-Path $stage $folder) -Recurse -Filter '*.gd') {
                $entry = 'assets/' + $script.FullName.Substring($stage.Length + 1).Replace('\','/')
                if (!$archive.GetEntry($entry) -and !$archive.GetEntry($entry + '.remap')) { throw "Script missing from APK: $entry" }
            }
        }
        $stream = $catalog.Open()
        try { $hash = (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash } finally { $stream.Dispose() }
        if ($hash -ne '5401de5a357fba34ca8e0c2c03c78a1431dcc46ecf0929ab827416f4255d14ff') { throw 'Packaged catalogue hash mismatch' }
        if ($archive.Entries.FullName -match '^assets/(tests|docs|tools)/') { throw 'Development resources found in APK' }
    } finally { $archive.Dispose() }
    New-Item -ItemType Directory -Force -Path (Split-Path $output) | Out-Null
    # Publish atomically and keep previous hard-linked acceptance artifacts intact.
    $pending = Join-Path (Split-Path $output) ($uniqueName + '.apk')
    try {
        if ([IO.Path]::GetPathRoot($fresh) -eq [IO.Path]::GetPathRoot($output)) {
            [IO.File]::Move($fresh,$pending)
        } else {
            [IO.File]::Copy($fresh,$pending)
        }
        if ([IO.File]::Exists($output)) { [IO.File]::Replace($pending,$output,[NullString]::Value) }
        else { [IO.File]::Move($pending,$output) }
    } finally {
        if ([IO.File]::Exists($pending)) { [IO.File]::Delete($pending) }
    }
    $digest = (Get-FileHash -LiteralPath $output -Algorithm SHA256).Hash
    Write-Output "APK=$output bytes=$((Get-Item -LiteralPath $output).Length) SHA256=$digest"
} finally {
    $env:JAVA_HOME = $previousJava
    $env:GRADLE_USER_HOME = $previousGradle
    if ((Test-Path -LiteralPath $work) -and
        [IO.Path]::GetFullPath($work) -eq [IO.Path]::Combine($tempRoot,$uniqueName) -and $uniqueName -match '^af-export-[0-9a-f]{16}$') {
        Remove-Item -LiteralPath $work -Recurse -Force
    }
}
