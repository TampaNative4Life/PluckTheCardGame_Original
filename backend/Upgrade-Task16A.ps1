# Task 16A | 2026-12-29 ET | Upgrade only the existing Task 16 local API.
# Preview and verified backup precede the additive schema commit. Application switch only after restricted test gate.
# Stage candidate under the restricted existing service; run both suites.
# Back up the original app, then switch only after tests pass; recover on failure.
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$PublishPath,
    [Parameter(Mandatory=$true)][string]$ManifestPath,
    [Parameter(Mandatory=$true)][string]$ManifestSha256,
    [Parameter(Mandatory=$true)][string]$SchemaPath,
    [Parameter(Mandatory=$true)][string]$SchemaSha256
)
$ErrorActionPreference='Stop'
$identity=[Security.Principal.WindowsIdentity]::GetCurrent()
if(-not ([Security.Principal.WindowsPrincipal]::new($identity)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){
    throw 'Windows administrator required for the existing application directory and task. SQL rights alone are insufficient.'
}
function Hash([string]$path){
    $sha=[Security.Cryptography.SHA256]::Create()
    $stream=[IO.File]::OpenRead($path)
    try { return ([BitConverter]::ToString($sha.ComputeHash($stream))).Replace('-','') }
    finally {$stream.Dispose();$sha.Dispose()}
}
$root='C:\ProgramData\PluckApi'
$app=Join-Path $root 'app'
$logs=Join-Path $root 'logs'
$testTask='PluckApiTask13Test'
$apiTask='PluckApi'
$dotnet='C:\Program Files\dotnet\dotnet.exe'
$unique=(Get-Date -Format yyyyMMdd_HHmmss)+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
$stage=Join-Path $root "stage16a_$unique"
$backup=Join-Path $root "backup16_$unique"
$log=Join-Path $logs "task16a_upgrade_$unique.log"
$testLog=Join-Path $logs "task16a_test_$unique.log"
$wrapper=Join-Path $app 'Run-Local.ps1'
$original=$null
$wrapperChanged=$false
$productionStopped=$false
$oldMoved=$false
$stageMoved=$false
$success=$false

function Wait-Health {
    for($i=0;$i-lt 30;$i++){
        try{
            $r=Invoke-RestMethod -Uri 'http://127.0.0.1:5178/health' -TimeoutSec 3
            if($r.status-eq 'ready'){return $true}
        }catch{}
        Start-Sleep -Seconds 1
    }
    return $false
}
function Wait-PortClosed {
    for($i=0;$i-lt 20;$i++){
        if(-not (Get-NetTCPConnection -LocalPort 5178 -State Listen -ErrorAction SilentlyContinue)){return $true}
        Start-Sleep -Seconds 1
    }
    return $false
}
if(-not (Test-Path -LiteralPath $wrapper) -or -not (Test-Path -LiteralPath $dotnet)){throw 'Existing Task 16 installation missing.'}
Start-Transcript -Path $log | Out-Null
try {
    $service="$env:COMPUTERNAME\PluckApiService"
    foreach($task in @($apiTask,$testTask)){
        $t=Get-ScheduledTask -TaskName $task
        $sid=([Security.Principal.NTAccount]::new($service)).Translate([Security.Principal.SecurityIdentifier]).Value
        $userSid=if($t.Principal.UserId -like 'S-1-*'){$t.Principal.UserId}else{
            ([Security.Principal.NTAccount]::new($t.Principal.UserId)).Translate([Security.Principal.SecurityIdentifier]).Value
        }
        if($userSid-ne $sid -or $t.Principal.RunLevel-ne 'Limited'){throw "Unexpected task principal: $task"}
    }
    if((Get-ScheduledTask -TaskName $testTask).State-eq 'Running'){throw 'Existing test task still running.'}
    if(Get-NetTCPConnection -LocalPort 5179 -State Listen -ErrorAction SilentlyContinue){throw 'Test port already in use.'}
    if((Hash $SchemaPath)-ne $SchemaSha256){throw 'SQL schema does not match the tested candidate.'}
    if((Hash $ManifestPath)-ne $ManifestSha256){throw 'Build manifest is not the verified manifest.'}
    $manifest=Get-Content -LiteralPath $ManifestPath -Raw|ConvertFrom-Json
    $source=(Resolve-Path -LiteralPath $PublishPath).Path
    if(@(Get-ChildItem -LiteralPath $source -Recurse -File).Count-ne @($manifest).Count){throw 'Publish file count mismatch.'}
    foreach($entry in $manifest){
        if([IO.Path]::IsPathRooted($entry.Path) -or $entry.Path-match '(^|[\\/])\.\.([\\/]|$)'){throw 'Unsafe manifest path.'}
        if((Hash (Join-Path $source $entry.Path))-ne $entry.Hash){throw "Build hash changed: $($entry.Path)"}
    }
    # Preserve the current production app and database. Migration tested before apply.
    $sqlcmd='C:\Program Files\Microsoft SQL Server\Client SDK\ODBC\170\Tools\Binn\SQLCMD.EXE'
    $sqlInstance="lpc:$env:COMPUTERNAME\SRROMANDO"
    $schemaState=& $sqlcmd -S $sqlInstance -E -d PluckGame -N -C -b -h -1 -W -Q "SET NOCOUNT ON; SELECT CASE WHEN OBJECT_ID('dbo.PluckPendingRegistration') IS NULL THEN 'ABSENT' ELSE 'PRESENT' END;"
    if($LASTEXITCODE-ne 0){throw 'Cannot inspect schema.'}
    if(($schemaState -join ' ') -match 'ABSENT'){
        & $sqlcmd -S $sqlInstance -E -d PluckGame -N -C -b -i $SchemaPath -v Apply=0
        if($LASTEXITCODE-ne 0){throw 'Schema preview failed.'}
        $backupSql="DECLARE @d nvarchar(4000)=CONVERT(nvarchar(4000),SERVERPROPERTY('InstanceDefaultBackupPath')); DECLARE @f nvarchar(4000)=@d+CASE WHEN RIGHT(@d,1)=N'\' THEN N'' ELSE N'\' END+N'PluckGame_Pre16A_$unique.bak'; BACKUP DATABASE PluckGame TO DISK=@f WITH COPY_ONLY,CHECKSUM; RESTORE VERIFYONLY FROM DISK=@f WITH CHECKSUM;"
        & $sqlcmd -S $sqlInstance -E -d master -N -C -b -Q $backupSql
        if($LASTEXITCODE-ne 0){throw 'Pre-upgrade backup verification failed.'}
        & $sqlcmd -S $sqlInstance -E -d PluckGame -N -C -b -i $SchemaPath -v Apply=1
        if($LASTEXITCODE-ne 0){throw 'Schema apply failed.'}
    } elseif(($schemaState -join ' ') -notmatch 'PRESENT'){throw 'Unexpected schema state.'}
    New-Item -ItemType Directory -Path $stage|Out-Null
    Copy-Item "$source\*" $stage -Recurse -Force
    foreach($entry in $manifest){if((Hash (Join-Path $stage $entry.Path))-ne $entry.Hash){throw "Stage hash mismatch: $($entry.Path)"}}
    $original=[IO.File]::ReadAllBytes($wrapper)
    [IO.File]::WriteAllBytes((Join-Path $stage 'Run-Local.ps1'),$original)
    $testWrapper=@'
param([switch]$SelfTest)
$ErrorActionPreference='Continue'
if(-not $SelfTest){throw 'Test-only wrapper. Do not start production during test.'}
Set-Location '@STAGE@'
& '@DOTNET@' 'Pluck.Api.dll' '--self-test' *> '@LOG@'
exit $LASTEXITCODE
'@
    $testWrapper=$testWrapper.Replace('@STAGE@',$stage).Replace('@DOTNET@',$dotnet).Replace('@LOG@',$testLog)
    $previous=(Get-ScheduledTaskInfo -TaskName $testTask).LastRunTime
    $wrapperChanged=$true
    [IO.File]::WriteAllText($wrapper,$testWrapper,[Text.UTF8Encoding]::new($false))
    Start-ScheduledTask -TaskName $testTask
    $deadline=(Get-Date).AddMinutes(12)
    do{
        Start-Sleep -Seconds 2
        $state=(Get-ScheduledTask -TaskName $testTask).State
        $info=Get-ScheduledTaskInfo -TaskName $testTask
        if($info.LastRunTime-gt $previous -and $state-ne 'Running'){break}
    }while((Get-Date)-lt $deadline)
    if($state-eq 'Running'){Stop-ScheduledTask -TaskName $testTask;throw 'Test timed out.'}
    if(-not (Test-Path -LiteralPath $testLog)){throw 'No fresh integration test log.'}
    $result=Get-Content -LiteralPath $testLog -Raw
    Write-Host $result
    if($info.LastRunTime-le $previous -or $info.LastTaskResult-ne 0 -or $result-notmatch '(?m)^TASK13_TESTS_PASSED\s*$' -or $result-notmatch '(?m)^TASK14_TESTS_PASSED\s*$' -or $result-notmatch '(?m)^TASK15_TESTS_PASSED\s*$' -or $result-notmatch '(?m)^TASK16_TESTS_PASSED\s*$' -or $result-notmatch '(?m)^TASK16_HTTP_TESTS_PASSED\s*$' -or $result-notmatch '(?m)^TASK16_BROWSER_TESTS_PASSED\s*$' -or $result-notmatch '(?m)^TASK16A_TESTS_PASSED\s*$' -or $result-notmatch '(?m)^TASK16A_AUTH_TESTS_PASSED\s*$' -or $result-notmatch '(?m)^TASK16A_ACCESS_TESTS_PASSED\s*$' -or $result-notmatch '(?m)^TASK16A_BROWSER_TESTS_PASSED\s*$'){
        throw 'Integration gate failed. Production API unchanged.'
    }
    [IO.File]::WriteAllBytes($wrapper,$original)
    $wrapperChanged=$false
    # Independent live SQL verification after the test transaction closes.
    $sql=@'
SET NOCOUNT ON;
IF (SELECT COUNT(*) FROM dbo.PluckUsers)<>1
 OR NOT EXISTS(SELECT 1 FROM dbo.PluckUsers WHERE PlayerID=202 AND IsActive=1 AND PasswordResetRequired=1)
 OR (SELECT COUNT(*) FROM dbo.PlayerEliteTitles)<>1
 OR (SELECT COUNT(*) FROM dbo.PlayerEliteTitleHistory)<>3
 OR NOT EXISTS(SELECT 1 FROM dbo.PlayerEliteTitles WHERE PlayerID=202 AND IsFounderSeat=1 AND IsActive=1 AND ProtectedUntilDate=DATETIME2FROMPARTS(2036,4,11,11,14,51,0,0))
 OR EXISTS(SELECT 1 FROM dbo.PluckAuthSessions)
 OR EXISTS(SELECT 1 FROM dbo.PluckMatches)
 OR EXISTS(SELECT 1 FROM dbo.PluckMatchPlayers)
 OR EXISTS(SELECT 1 FROM dbo.PluckHands)
 OR EXISTS(SELECT 1 FROM dbo.PluckHandPlayers)
 OR EXISTS(SELECT 1 FROM dbo.PluckTricks)
 OR EXISTS(SELECT 1 FROM dbo.PluckTrickPlays)
 OR EXISTS(SELECT 1 FROM dbo.PluckExchanges)
 OR EXISTS(SELECT 1 FROM dbo.PluckHandCards)
 OR EXISTS(SELECT 1 FROM dbo.PluckMatchPauses)
 OR EXISTS(SELECT 1 FROM dbo.PluckMatchInitialPick)
 OR EXISTS(SELECT 1 FROM dbo.PluckSyncGames)
 OR EXISTS(SELECT 1 FROM dbo.PluckSyncReceipts)
 OR EXISTS(SELECT 1 FROM dbo.PluckPendingRegistration)
 OR EXISTS(SELECT 1 FROM dbo.PluckLoginGuard)
 OR EXISTS(SELECT 1 FROM dbo.PluckSecurityHistory)
 OR EXISTS(SELECT 1 FROM dbo.PluckEmailProof)
 OR EXISTS(SELECT 1 FROM dbo.PluckRecoveryTokens)
 THROW 51144,'Post-test baseline changed.',1;
SELECT 'TASK16A_ROLLBACK_VERIFIED';
'@
    $sqlcmd='C:\Program Files\Microsoft SQL Server\Client SDK\ODBC\170\Tools\Binn\SQLCMD.EXE'
    & $sqlcmd -S "lpc:$env:COMPUTERNAME\SRROMANDO" -E -d PluckGame -N -C -b -Q $sql
    if($LASTEXITCODE-ne 0){throw 'Post-test database verification failed.'}
    # Confirm the old API remains available before taking it out of service.
    if(-not (Wait-Health)){throw 'Original API not ready; do not switch.'}
    Stop-ScheduledTask -TaskName $apiTask
    $productionStopped=$true
    if(-not (Wait-PortClosed)){throw 'Production port did not close; no files switched.'}
    Move-Item -LiteralPath $app -Destination $backup
    $oldMoved=$true
    Move-Item -LiteralPath $stage -Destination $app
    $stageMoved=$true
    Start-ScheduledTask -TaskName $apiTask
    if(-not (Wait-Health)){throw 'New API health check failed.'}
    $listener=@(Get-NetTCPConnection -LocalPort 5178 -State Listen)
    if($listener.Count-ne 1 -or $listener[0].LocalAddress-ne '127.0.0.1'){throw 'Unexpected listener.'}
    $page=Invoke-WebRequest -Uri 'http://127.0.0.1:5178/account.html' -UseBasicParsing -TimeoutSec 5
    if($page.StatusCode-ne 200 -or $page.Content-notmatch 'Your Pluck account'){throw 'Account page unavailable.'}
    $arena=Invoke-WebRequest -Uri 'http://127.0.0.1:5178/play/demo2.html' -UseBasicParsing -TimeoutSec 5
    $practice=Invoke-WebRequest -Uri 'http://127.0.0.1:5178/play/game.html' -UseBasicParsing -TimeoutSec 5
    if($arena.StatusCode-ne 200 -or $practice.StatusCode-ne 200 -or $arena.Content-notmatch 'game-sync.js\?v=task16a' -or $practice.Content-notmatch 'game-sync.js\?v=task16a'){throw 'Local game assets not ready.'}
    Add-Type -AssemblyName System.Net.Http
    $handler=New-Object System.Net.Http.HttpClientHandler
    $handler.AllowAutoRedirect=$false
    $client=New-Object System.Net.Http.HttpClient($handler)
    try{
        $r=$client.GetAsync('http://127.0.0.1:5178/real/demo2.html').GetAwaiter().GetResult()
        if([int]$r.StatusCode-ne 302 -or $r.Headers.Location.ToString()-ne '/account.html'){throw 'Anonymous real Arena access gate failed.'}
    }finally{$client.Dispose();$handler.Dispose()}
    $success=$true
    Write-Host 'TASK16A_LOCAL_API_READY'
    Write-Host "Original Task 16 application backed up at $backup"
    Write-Host 'Account page: http://127.0.0.1:5178/account.html'
    Write-Host 'Protected Arena: http://127.0.0.1:5178/real/demo2.html'
} catch {
    Write-Host "TASK16A_UPGRADE_FAILED: $($_.Exception.Message)"
    throw
} finally {
    if($wrapperChanged -and $original){
        try{ if((Get-ScheduledTask -TaskName $testTask).State-eq 'Running'){Stop-ScheduledTask -TaskName $testTask};[IO.File]::WriteAllBytes($wrapper,$original) }catch{Write-Host 'Restore of test wrapper requires administrator review.'}
    }
    if(-not $success -and $productionStopped){
        try{
            Stop-ScheduledTask -TaskName $apiTask -ErrorAction SilentlyContinue
            if(-not (Wait-PortClosed)){throw 'Replacement listener still running.'}
            if($stageMoved){Move-Item -LiteralPath $app -Destination $stage}
            if($oldMoved){Move-Item -LiteralPath $backup -Destination $app}
            Start-ScheduledTask -TaskName $apiTask
            if(Wait-Health){Write-Host 'TASK16_RESTORED'}else{Write-Host 'TASK16_RESTORE_HEALTH_FAILED'}
        }catch{Write-Host "Manual administrator recovery required: $($_.Exception.Message)"}
    }
    Stop-Transcript|Out-Null
}
