param([Parameter(Mandatory)][string]$Android,[Parameter(Mandatory)][string]$Preset)
$ErrorActionPreference='Stop'
# The export scratch contains a private copy of the AAR from the verified
# official source ZIP. Drop only ABI directories explicitly disabled in Godot.
$disabled=@(Select-String -LiteralPath $Preset -Pattern '^architectures/([a-zA-Z0-9_-]+)=false$' |
    ForEach-Object { $_.Matches[0].Groups[1].Value })
$aar=Join-Path $Android 'libs/debug/godot-lib.template_debug.aar'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive=[IO.Compression.ZipFile]::Open($aar,[IO.Compression.ZipArchiveMode]::Update)
try {
    foreach ($entry in @($archive.Entries)) {
        if ($entry.FullName -match '^jni/([^/]+)/' -and $Matches[1] -in $disabled) { $entry.Delete() }
    }
} finally { $archive.Dispose() }
# Gradle already obtains the AAR through debugImplementation. Only add loose
# JNI files to the JNI source set, avoiding a second staging copy of the AAR.
$gradle=Join-Path $Android 'build.gradle'
$libs=Join-Path $Android 'libs/debug'
if (@(Get-ChildItem -LiteralPath $libs -Recurse -File -Filter '*.so').Count -eq 0) {
    $text=[IO.File]::ReadAllText($gradle)
    $original="debug.jniLibs.srcDirs = ['libs/debug', 'libs/debug/vulkan_validation_layers']"
    $text=$text.Replace($original,"debug.jniLibs.srcDirs = ['libs/debug/vulkan_validation_layers']")
    [IO.File]::WriteAllText($gradle,$text)
}
