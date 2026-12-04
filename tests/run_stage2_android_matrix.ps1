param(
    [Parameter(Mandatory)][string]$Apk,
    [Parameter(Mandatory)][string]$Proof,
    [Parameter(Mandatory)][string]$Output,
    [Parameter(Mandatory)][string]$Python,
    [Parameter(Mandatory)][string]$Adb,
    [switch]$VerifyEngine,
    [ValidateSet('activity','gallery','locale','paid','zoom','performance','presentation','navigation','items','paid-upgrade','lifecycle-diagnostic','stress-60')]
    [string[]]$Phase=@('activity','gallery','locale','paid','zoom','performance','presentation','navigation','items','paid-upgrade')
)
$ErrorActionPreference='Stop'
$apkFile=(Resolve-Path -LiteralPath $Apk).Path
$proofDir=(Resolve-Path -LiteralPath $Proof).Path
$root=(Resolve-Path -LiteralPath $Output).Path
$serial='127.0.0.1:5595'
$target=@('-P','5047','-s',$serial)
if ((& $Adb @target shell getprop ro.boot.qemu.avd_name).Trim() -ne 'ArrowFlow1F1' -or
    (& $Adb @target shell getprop ro.boot.qemu).Trim() -ne '1' -or
    (& $Adb @target shell getprop sys.boot_completed).Trim() -ne '1') { throw 'Booted ArrowFlow1F1 required' }
$pkg=(& $Adb @target shell pm path com.romiqolab.arrowflow).Trim()
if ($pkg -notmatch '^package:(/data/app/.+/base\.apk)$') {throw 'Installed application missing'}
$installed=(& $Adb @target shell sha256sum $Matches[1]).Split(' ')[0]
if ($installed -ne (Get-FileHash -LiteralPath $apkFile).Hash) { throw 'Installed APK differs' }
$common=@('--adb',$Adb,'--serial',$serial,'--server-port','5047')
$lock=[IO.File]::Open((Join-Path $root 'android-qa.lock'),'OpenOrCreate','ReadWrite','None')
$failed=@()
try {
    $others=Get-CimInstance Win32_Process -Filter "Name='python.exe'" | Where-Object {
        $_.CommandLine -match 'android_(neon|activity_gate|night04|stage_1e_3b_2_fix2)' -and
        $_.CommandLine -match '127\.0\.0\.1:5595'
    }
    if ($others) {throw 'Another Android input test owns the AVD'}
    foreach($name in $Phase){
        if ([IO.DriveInfo]::new('C').AvailableFreeSpace -lt 15GB){ throw 'Disk threshold' }
        $extra=@()
        switch($name){
            'activity'     {$test='android_activity_gate'; $extra=@('--neon','--paid-back-confirmation')}
            'stress-60'    {$test='android_activity_gate'; $extra=@('--neon','--stress-60')}
            'lifecycle-diagnostic' {$test='android_activity_gate'; $extra=@('--neon','--diagnose','stress','recording','original-recreation','replace','--diagnostic-replace-start','26')}
            'gallery'      {$test='android_neon_gallery'}
            'locale'       {$test='android_neon_locale'}
            'paid'         {$test='android_neon_paid'; $extra=@('--proof',$proofDir)}
            'items'        {$test='android_neon_item_actions'}
            'paid-upgrade' {$test='android_neon_paid_upgrade'; $extra=@('--previous','build/night04/arrow-flow-night04-final.apk')}
            'zoom'         {$test='android_night04_zoom'; $extra=@('--neon')}
            'performance'  {$test='android_night04_performance'; $extra=@('--neon')}
            'presentation' {$test='android_night04_presentation'; $extra=@('--neon')}
            'navigation'   {$test='android_stage_1e_3b_2_fix2'; $extra=@('navigation','--neon')}
        }
        $dir=Join-Path $root ("$name-"+(Get-Date -Format 'yyyyMMdd-HHmmss'))
        if($name -eq 'activity' -and $VerifyEngine){$extra+='--verify-engine'}
        if($name -in ('activity','navigation','stress-60')){
            & $Python -B tests/archive_android_qa_profile.py @common --manifest-dir "$dir-prior"
            if($LASTEXITCODE){throw "Preserving synthetic profile failed before $name"}
        }
        & $Python -B -u "tests/$test.py" @extra @common --apk $apkFile --output $dir *> "$dir.log"
        $code=$LASTEXITCODE
        if($name -eq 'activity' -and $code -eq 0){
            & $Python -B tests/audit_android_activity_gate.py $dir $apkFile > "$dir/audit.json"
            $code=$LASTEXITCODE
        }
        [ordered]@{phase=$name;apk_sha256=$installed;exit_code=$code;directory=$dir} |
            ConvertTo-Json -Compress | Add-Content -LiteralPath (Join-Path $root 'runs.jsonl')
        if($code -ne 0){$failed+=$name}
    }
} finally {
    $lock.Dispose()
}
if($failed.Count){throw ("Failed Android phases: "+($failed -join ', '))}
