# Task 13 | One-time elevated install of the isolated local API.
# Use only after reviewing this script and successfully building/publishing backend.
# No firewall rule, public listener, login for SQL authentication, or game changes.
[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$PublishPath,
      [Parameter(Mandatory=$true)][string]$ManifestPath)
$ErrorActionPreference = 'Stop'
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = [Security.Principal.WindowsPrincipal]::new($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Open Windows PowerShell as Administrator and run this command again.'
}
$root = 'C:\ProgramData\PluckApi'
$name = 'PluckApiService'
$login = "$env:COMPUTERNAME\$name"
$testTask = 'PluckApiTask13Test'
$apiTask = 'PluckApi'
$instance = "lpc:$env:COMPUTERNAME\SRROMANDO"
$dotnet = 'C:\Program Files\dotnet\dotnet.exe'
$agent = Get-LocalUser -Name PluckSqlAgent
$agentSid = $agent.SID.Value
$source = (Resolve-Path -LiteralPath $PublishPath).Path
$manifest = Get-Content -LiteralPath $ManifestPath -Raw | ConvertFrom-Json
if (-not (Test-Path -LiteralPath "$source\Pluck.Api.dll") -or -not (Test-Path -LiteralPath $dotnet)) {
    throw 'The verified published API or .NET runtime is missing.'
}
$actual = @(Get-ChildItem -LiteralPath $source -Recurse -File)
if ($actual.Count -ne @($manifest).Count) { throw 'Publish manifest count mismatch.' }
foreach ($entry in $manifest) {
    if ([IO.Path]::IsPathRooted($entry.Path) -or $entry.Path -match '(^|[\\/])\.\.([\\/]|$)') { throw 'Unsafe manifest path.' }
    $file = Join-Path $source $entry.Path
    if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $entry.Hash) { throw "Publish hash mismatch: $($entry.Path)" }
}
if ((Test-Path -LiteralPath $root) -or (Get-LocalUser -Name $name -ErrorAction SilentlyContinue) -or
    (Get-ScheduledTask -TaskName $testTask -ErrorAction SilentlyContinue) -or
    (Get-ScheduledTask -TaskName $apiTask -ErrorAction SilentlyContinue)) {
    throw 'A Pluck API account, folder or task already exists. Stop and review; no existing installation will be overwritten.'
}
if (Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue | Where-Object { $_.LocalPort -in 5178,5179 }) {
    throw 'Port 5178 or 5179 is already in use.'
}
$sqlcmd = (Get-Command sqlcmd -ErrorAction Stop).Source
# Verify this elevated session is also an existing SQL administrator, before creating anything.
$check = & $sqlcmd -S $instance -E -d PluckGame -b -h -1 -W -Q "SET NOCOUNT ON; SELECT CASE WHEN IS_SRVROLEMEMBER('sysadmin')=1 AND OBJECT_ID('dbo.usp_ImportPluckMatchJson','P') IS NOT NULL AND SUSER_ID('$login') IS NULL AND USER_ID('$login') IS NULL THEN 'READY' ELSE 'STOP' END;"
if ($LASTEXITCODE -ne 0 -or ($check -join '').Trim() -ne 'READY') {
    throw 'SQL administrative access or Task 12 procedure check failed; no account created.'
}

# Explicitly grant only the required batch logon right. The same native API
# succeeded in the Task 13 laptop repair; no other account or right is changed.
# Task Scheduler registration alone did not grant this right on the test laptop.
if (-not ('PluckBatchPermission' -as [type])) {
    Add-Type @'
using System;
using System.Runtime.InteropServices;
using System.ComponentModel;

public static class PluckBatchPermission
{
    [StructLayout(LayoutKind.Sequential)]
    struct Attributes
    {
        public uint Length;
        public IntPtr RootDirectory;
        public IntPtr ObjectName;
        public uint Flags;
        public IntPtr SecurityDescriptor;
        public IntPtr SecurityQualityOfService;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct UnicodeString
    {
        public ushort Length;
        public ushort MaximumLength;
        public IntPtr Buffer;
    }

    [DllImport("advapi32.dll")]
    static extern uint LsaOpenPolicy(
        IntPtr system, ref Attributes attributes,
        uint access, out IntPtr policy);

    [DllImport("advapi32.dll")]
    static extern uint LsaAddAccountRights(
        IntPtr policy, IntPtr sid,
        ref UnicodeString right, uint count);

    [DllImport("advapi32.dll")]
    static extern uint LsaClose(IntPtr policy);

    [DllImport("advapi32.dll")]
    static extern uint LsaNtStatusToWinError(uint status);

    static void Check(uint status)
    {
        if (status != 0)
            throw new Win32Exception(
                (int)LsaNtStatusToWinError(status));
    }

    public static void Grant(byte[] sid)
    {
        Attributes attributes = new Attributes();
        IntPtr policy;
        Check(LsaOpenPolicy(IntPtr.Zero,
            ref attributes, 0x810, out policy));

        GCHandle handle = GCHandle.Alloc(
            sid, GCHandleType.Pinned);

        string name = "SeBatchLogonRight";
        IntPtr buffer = Marshal.StringToHGlobalUni(name);

        try
        {
            UnicodeString right = new UnicodeString();
            right.Length = (ushort)(name.Length * 2);
            right.MaximumLength = (ushort)(right.Length + 2);
            right.Buffer = buffer;

            Check(LsaAddAccountRights(
                policy, handle.AddrOfPinnedObject(),
                ref right, 1));
        }
        finally
        {
            Marshal.FreeHGlobal(buffer);
            handle.Free();
            LsaClose(policy);
        }
    }
}
'@
}

# A unique random password is used only to register the two limited scheduled
# tasks. Neither the password nor the independent operator key is printed.
$rng = [Security.Cryptography.RandomNumberGenerator]::Create()
try {
    $bytes = New-Object byte[] 48
    $rng.GetBytes($bytes)
    $password = [Convert]::ToBase64String($bytes) + 'Aa9!'
    $secure = ConvertTo-SecureString $password -AsPlainText -Force
    New-LocalUser -Name $name -Password $secure -Description 'Restricted local Pluck API identity' -UserMayNotChangePassword -PasswordNeverExpires | Out-Null
    $account = Get-LocalUser -Name $name
    $sid = $account.SID.Value
    $sidBytes = New-Object byte[] $account.SID.BinaryLength
    $account.SID.GetBinaryForm($sidBytes, 0)
    [PluckBatchPermission]::Grant($sidBytes)
    Write-Host 'Batch logon permission granted to PluckApiService.'
    # Do not add the account to Administrators or any additional privileged group.
    New-Item -ItemType Directory -Path $root | Out-Null
    & icacls.exe $root /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' ("*$sid"+':(OI)(CI)RX') ("*$agentSid"+':RX') | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Could not restrict deployment ACL.' }
    $app = New-Item -ItemType Directory -Path "$root\app"
    $logs = New-Item -ItemType Directory -Path "$root\logs"
    $config = New-Item -ItemType Directory -Path "$root\config"
    & icacls.exe $logs.FullName /grant:r ("*$sid"+':(OI)(CI)M') ("*$agentSid"+':(OI)(CI)RX') | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Could not restrict log ACL.' }
    Copy-Item -Path "$source\*" -Destination $app.FullName -Recurse -Force
    foreach ($entry in $manifest) {
        if ((Get-FileHash -LiteralPath (Join-Path $app.FullName $entry.Path) -Algorithm SHA256).Hash -ne $entry.Hash) {
            throw "Installed API hash mismatch: $($entry.Path)"
        }
    }
    $keyBytes = New-Object byte[] 32
    $rng.GetBytes($keyBytes)
    $key = ([BitConverter]::ToString($keyBytes)).Replace('-','')
    [IO.File]::WriteAllText("$root\config\operator.key", $key, [Text.UTF8Encoding]::new($false))
    # Key inherits only SYSTEM/admin full access and service-account read access.
    # SentinelX's agent account has no key-file read permission.
    $sql = @"
SET XACT_ABORT ON;
BEGIN TRY
  BEGIN TRANSACTION;
  CREATE LOGIN [$login] FROM WINDOWS WITH DEFAULT_DATABASE=[PluckGame];
  USE [PluckGame];
  CREATE USER [$login] FOR LOGIN [$login];
  GRANT EXECUTE ON OBJECT::dbo.usp_ImportPluckMatchJson TO [$login];
  COMMIT TRANSACTION;
END TRY
BEGIN CATCH
  IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
  THROW;
END CATCH;
"@
    $sqlFile = "$root\config\grant.sql"
    [IO.File]::WriteAllText($sqlFile, $sql)
    & $sqlcmd -S $instance -E -d PluckGame -b -i $sqlFile
    if ($LASTEXITCODE -ne 0) { throw 'Restricted SQL login creation failed. Stop and review.' }
    # The wrapper writes logs only, and launches the API under the task account.
    $wrapper = @'
param([switch]$SelfTest)
$ErrorActionPreference = 'Continue'
$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
Set-Location 'C:\ProgramData\PluckApi\app'
if ($SelfTest) {
    & 'C:\Program Files\dotnet\dotnet.exe' 'Pluck.Api.dll' '--self-test' *> 'C:\ProgramData\PluckApi\logs\test.log'
} else {
    & 'C:\Program Files\dotnet\dotnet.exe' 'Pluck.Api.dll' *> 'C:\ProgramData\PluckApi\logs\api.log'
}
exit $LASTEXITCODE
'@
    [IO.File]::WriteAllText("$app\Run-Local.ps1", $wrapper)
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew
    foreach ($task in @($testTask,$apiTask)) {
        $suffix = if ($task -eq $testTask) { ' -SelfTest' } else { '' }
        $action = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument ('-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "C:\ProgramData\PluckApi\app\Run-Local.ps1"' + $suffix) -WorkingDirectory $app.FullName
        Register-ScheduledTask -TaskName $task -Action $action -Settings $settings -User $login -Password $password -RunLevel Limited -Description 'Local Pluck API, no automatic startup' | Out-Null
    }
    Write-Host 'Restricted account, SQL permission and tasks created. Starting rollback-only integration tests...'
    Start-ScheduledTask -TaskName $testTask
    $deadline = (Get-Date).AddMinutes(9)
    do {
        Start-Sleep -Seconds 2
        $state = (Get-ScheduledTask -TaskName $testTask).State
        $testLog = if (Test-Path "$logs\test.log") { Get-Content "$logs\test.log" -Raw } else { '' }
        if ($testLog -match 'TASK13_TESTS_PASSED' -and $state -ne 'Running') { break }
        if ($state -ne 'Running' -and (Test-Path "$logs\test.log") -and $testLog -notmatch 'TASK13_TESTS_PASSED') {
            throw 'Integration tests stopped without PASS. The production listener was NOT started. Review test.log.'
        }
    } while ((Get-Date) -lt $deadline)
    if ($testLog -notmatch 'TASK13_TESTS_PASSED' -or (Get-ScheduledTaskInfo -TaskName $testTask).LastTaskResult -ne 0) {
        throw 'Integration tests failed or timed out. The production listener was NOT started.'
    }
    Write-Host 'Integration tests passed. Starting the local API.'
    Start-ScheduledTask -TaskName $apiTask
    $ready = $false
    for ($i=0;$i -lt 20;$i++) {
        Start-Sleep -Seconds 1
        try {
            $health = Invoke-RestMethod -Uri 'http://127.0.0.1:5178/health' -TimeoutSec 3
            if ($health.status -eq 'ready') { $ready=$true; break }
        } catch {}
    }
    if (-not $ready) { throw 'Production API health check failed. Review api.log.' }
    Write-Host 'TASK13_LOCAL_API_READY'
    Write-Host 'Local test page: http://127.0.0.1:5178/api-test.html'
    Write-Host 'Operator key is stored privately. Do not share it in chat.'
} finally {
    $rng.Dispose()
    if ($bytes) { [Array]::Clear($bytes,0,$bytes.Length) }
    if ($keyBytes) { [Array]::Clear($keyBytes,0,$keyBytes.Length) }
    Remove-Variable password,secure,key -ErrorAction SilentlyContinue
}
