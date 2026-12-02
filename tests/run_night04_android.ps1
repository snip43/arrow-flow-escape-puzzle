param(
    [Parameter(Mandatory)][string]$Apk,
    [Parameter(Mandatory)][string]$Output,
    [Parameter(Mandatory)][string]$Python,
    [Parameter(Mandatory)][ValidateSet('upgrade','presentation','zoom','shared','expansion','original','performance','navigation','matrix')][string[]]$Phases,
    [switch]$VerifyMigratedWin,
    [string]$Adb = "$env:LOCALAPPDATA/Android/Sdk/platform-tools/adb.exe"
)
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$apkPath=(Resolve-Path $Apk).Path
$out=(New-Item -Type Directory -Force $Output).FullName
$transport=@('-P','5047','-s','127.0.0.1:5595')
if (((& $Adb @transport shell getprop ro.boot.qemu.avd_name) -join '').Trim() -ne 'ArrowFlow1F1'){throw 'Dedicated AVD required'}
$opts=@('--adb',$Adb,'--serial','127.0.0.1:5595','--server-port','5047')
function Invoke-QA([string]$tag,[string[]]$arguments){
    if([IO.DriveInfo]::new('C').AvailableFreeSpace -lt 15GB){throw 'Disk below 15 GiB'}
    if(Test-Path "$out/$tag.stdout"){throw "Evidence already exists for $tag"}
    $process=Start-Process -FilePath $Python -ArgumentList @($arguments|ForEach-Object {'"'+$_+'"'}) -WorkingDirectory $repo -WindowStyle Hidden -PassThru -RedirectStandardOutput "$out/$tag.stdout" -RedirectStandardError "$out/$tag.stderr"
    while(!$process.WaitForExit(5000)){
        $ram=(Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory*1KB
        $disk=[IO.DriveInfo]::new('C').AvailableFreeSpace
        "$([DateTime]::UtcNow.ToString('o')) $ram $disk" | Add-Content "$out/resources.tsv"
        if($disk -lt 15GB){& taskkill.exe /PID $process.Id /T /F|Out-Null;throw 'Disk below 15 GiB'}
    }
    if($process.ExitCode){Get-Content "$out/$tag.stderr" -Tail 12;throw "Failed $tag ($($process.ExitCode))"}
    $tag | Add-Content "$out/completed.txt"
}
foreach($phase in $Phases){
    if($phase -in 'matrix','navigation','upgrade'){
        Invoke-QA "archive-$phase" (@('-B','tests/archive_android_qa_profile.py')+$opts+@('--manifest-dir',"$out/archives"))
    }
    $common=$opts+@('--apk',$apkPath,'--output',"$out/$phase")
    switch($phase){
        'upgrade'{
            $old=Join-Path $repo 'build/day03/gate-b-20261202-211123.apk'
            if((Get-FileHash $old).Hash.ToLowerInvariant() -ne '4ad64528ee107905a62824aa9a790c552c4577b1b9c9694d9789c784190d6b71'){throw 'Baseline APK mismatch'}
            $install=& $Adb @transport install -r $old
            if($LASTEXITCODE -or $install -notcontains 'Success'){throw 'Baseline install failed'}
            $upgradeArgs=@('-B','tests/android_booster_shop.py')+$common
            if($VerifyMigratedWin){$upgradeArgs+='--verify-migrated-win'}
            Invoke-QA $phase $upgradeArgs
        }
        'presentation'{Invoke-QA $phase (@('-B','tests/android_night04_presentation.py')+$common)}
        'zoom'{Invoke-QA $phase (@('-B','tests/android_night04_zoom.py')+$common)}
        'shared'{Invoke-QA $phase (@('-B','tests/android_shared_rush.py','--exercise-only')+$common)}
        'expansion'{Invoke-QA $phase (@('-B','tests/android_rush_expansion.py','--exercise-only','--night04')+$common)}
        'original'{Invoke-QA $phase (@('-B','tests/android_rush_boosters.py','exercise','--night04','--contact-map','build/night02/c-contact.json')+$common)}
        'performance'{Invoke-QA $phase (@('-B','tests/android_night04_performance.py')+$common)}
        'navigation'{Invoke-QA $phase (@('-B','tests/android_stage_1e_3b_2_fix2.py','navigation','--night04')+$common)}
        'matrix'{
            Invoke-QA $phase (@('-B','tests/android_activity_gate.py','--night04','--paid-back-confirmation')+$common)
            Invoke-QA 'audit' @('-B','tests/audit_android_activity_gate.py',"$out/matrix",$apkPath)
        }
    }
}
