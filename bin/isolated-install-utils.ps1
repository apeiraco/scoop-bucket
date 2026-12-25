#Requires -Version 5.1

function Invoke-InstallerSandbox {
    param([string]$Source, [string]$OutputDir)

    $wsb = Get-Command wsb.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (!$wsb) { throw 'Windows Sandbox CLI (wsb.exe) is unavailable.' }
    $id = [guid]::NewGuid().ToString()
    $sourceXml = [Security.SecurityElement]::Escape($Source)
    $outputXml = [Security.SecurityElement]::Escape($OutputDir)
    $config = @"
<Configuration>
<Networking>Disable</Networking>
<ClipboardRedirection>Disable</ClipboardRedirection>
<VGpu>Disable</VGpu>
<MappedFolders>
<MappedFolder><HostFolder>$sourceXml</HostFolder><SandboxFolder>C:\input</SandboxFolder><ReadOnly>true</ReadOnly></MappedFolder>
<MappedFolder><HostFolder>$outputXml</HostFolder><SandboxFolder>C:\out</SandboxFolder><ReadOnly>false</ReadOnly></MappedFolder>
</MappedFolders>
</Configuration>
"@
    & $wsb start --id $id --config ($config -replace '[\r\n]', '')
    if ($LASTEXITCODE -ne 0) { throw 'Windows Sandbox failed to start. Check whether another sandbox is open.' }
    try {
        & $wsb exec --id $id --run-as System --command 'cmd.exe /d /c C:\input\export.cmd'
        if ($LASTEXITCODE -ne 0) { throw 'Windows Sandbox command failed.' }
    } finally {
        & $wsb stop --id $id
        if ($LASTEXITCODE -ne 0) { Write-Warning "Could not stop Windows Sandbox $id." }
    }
}

function Get-ActiveInstallerDesktop {
    # WTS returns console and RDP session state without parsing localized quser output.
    if (!('ScoopInstallerDesktop' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class ScoopInstallerDesktop {
    [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
    public struct Session {
        public int ExecEnvId, State, Id;
        public string Name, Host, User, Domain, Farm;
    }
    [DllImport("wtsapi32.dll", EntryPoint="WTSEnumerateSessionsExW", SetLastError=true)]
    static extern bool Enumerate(IntPtr server, ref int level, int filter, out IntPtr data, out int count);
    [DllImport("wtsapi32.dll", EntryPoint="WTSFreeMemoryExW")]
    static extern bool Free(int type, IntPtr data, int count);
    public static Session[] List() {
        int level = 1, count;
        IntPtr data;
        if (!Enumerate(IntPtr.Zero, ref level, 0, out data, out count))
            throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
        try {
            Session[] sessions = new Session[count];
            int size = Marshal.SizeOf(typeof(Session));
            for (int i = 0; i < count; i++)
                sessions[i] = (Session)Marshal.PtrToStructure(IntPtr.Add(data, i * size), typeof(Session));
            return sessions;
        } finally { Free(2, data, count); }
    }
}
'@
    }
    Select-InstallerDesktop -Sessions ([ScoopInstallerDesktop]::List()) -Identity ([Security.Principal.WindowsIdentity]::GetCurrent().Name)
}

function Select-InstallerDesktop {
    param($Sessions, [string]$Identity)
    $active = $Sessions | Where-Object {
        $_.State -eq 0 -and $_.Id -gt 0 -and "$($_.Domain)\$($_.User)" -eq $Identity
    } | Sort-Object Id | Select-Object -First 1
    if (!$active) { throw 'Connect a console or RDP desktop as the same Windows user before installing over SSH.' }
    return $active.Id
}

function Invoke-SandboxieDesktopTask {
    param([string]$Launcher, [string]$Arguments, [int]$SessionId)

    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $scheduler = New-Object -ComObject Schedule.Service
    $scheduler.Connect()
    $folder = $scheduler.GetFolder('\')
    $task = $scheduler.NewTask(0)
    $task.Principal.UserId = $identity.User.Value
    $task.Principal.LogonType = 3 # TASK_LOGON_INTERACTIVE_TOKEN
    $task.Settings.DisallowStartIfOnBatteries = $false
    $task.Settings.StopIfGoingOnBatteries = $false
    $task.Settings.ExecutionTimeLimit = 'PT3M'
    $action = $task.Actions.Create(0)
    $action.Path = $Launcher
    $action.Arguments = $Arguments
    $name = 'Scoop-Sandboxie-' + [guid]::NewGuid()
    # Create only, without credentials, triggers or a higher run level.
    $registered = $folder.RegisterTaskDefinition($name, $task, 2, $identity.User.Value, $null, 3)
    try {
        Write-Host "Running Sandboxie in desktop session $SessionId for $($identity.Name)."
        $running = $registered.RunEx($null, 4, $SessionId, $identity.Name) # TASK_RUN_USE_SESSION_ID
        $timer = [Diagnostics.Stopwatch]::StartNew()
        # The running instance disappears on completion, so poll the registration.
        do {
            Start-Sleep -Milliseconds 500
            $current = $folder.GetTask($name)
            if ($current.State -notin 2, 4 -and $current.LastTaskResult -notin 0x41301, 0x41303) {
                return $current.LastTaskResult
            }
            if ($timer.Elapsed.TotalSeconds -ge 180) {
                $running.Stop()
                throw 'Sandboxie desktop task timed out.'
            }
        } while ($true)
    } finally {
        $folder.DeleteTask($name, 0)
    }
}

function Invoke-InstallerSandboxie {
    param([string]$Source, [string]$OutputDir)

    $service = Get-Service SbieSvc -ErrorAction SilentlyContinue
    if (!$service -or $service.Status -ne 'Running') { throw 'Sandboxie Plus service is unavailable.' }
    $desktop = if ([Diagnostics.Process]::GetCurrentProcess().SessionId -eq 0) { Get-ActiveInstallerDesktop }
    $image = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\SbieSvc').ImagePath
    $homeDir = Split-Path -Parent $image.Trim('"')
    $ini = Join-Path $homeDir 'SbieIni.exe'
    $start = Join-Path $homeDir 'Start.exe'
    $box = 'Scoop' + [guid]::NewGuid().ToString('N').Substring(0, 16)
    # Sandboxie mirrors absolute paths under its root. Keep both paths short.
    $tempRoot = (Get-Item -LiteralPath $env:TEMP).FullName
    $work = Join-Path $tempRoot $box
    $root = Join-Path $work 'box'
    # Sandboxie redirects guest writes to a virtual drive under FileRootPath.
    $script = Get-Content -LiteralPath "$Source\export.cmd" -Raw
    $script = $script.Replace('C:\out', "C:\$box")

    New-Item -ItemType Directory -Path $work | Out-Null
    try {
        Copy-Item -LiteralPath "$Source\setup.exe" -Destination $work
        Set-Content -LiteralPath "$work\export.cmd" -Value $script -Encoding Ascii
        & $ini set $box FileRootPath $root
        & $ini set $box Enabled y
        & $ini set $box AutoRecover n
        & $ini set $box AllowNetworkAccess n
        & $ini set $box BlockNetworkFiles y
        if ((& $ini queryex $box FileRootPath) -ne $root -or (& $ini query $box Enabled) -ne 'y' -or
            (& $ini query $box AllowNetworkAccess) -ne 'n') {
            throw 'Could not configure the temporary Sandboxie box.'
        }
        $arguments = "/box:$box /silent /wait /hide_window cmd.exe /d /c ""$work\export.cmd"""
        if ($desktop) {
            $exitCode = Invoke-SandboxieDesktopTask -Launcher $start -Arguments $arguments -SessionId $desktop
        } else {
            $process = Start-Process -FilePath $start -ArgumentList $arguments -WindowStyle Hidden -PassThru
            if (!$process.WaitForExit(180000)) { throw 'Sandboxie setup timed out.' }
            $exitCode = $process.ExitCode
        }
        $export = "$root\drive\C\$box"
        if ($exitCode -ne 0 -or !(Test-Path -LiteralPath "$export\complete")) {
            throw "Sandboxie export failed (exit $exitCode)."
        }
        Copy-Item -LiteralPath "$export\app" -Destination $OutputDir -Recurse
        Move-Item -LiteralPath "$export\complete" -Destination $OutputDir
    } finally {
        if ((& $ini queryex $box FileRootPath) -eq $root) {
            Start-Process -FilePath $start -ArgumentList "/box:$box /silent /terminate" -WindowStyle Hidden -Wait
            & $ini set $box '*'
        }
        if ([IO.Path]::GetDirectoryName($work) -eq $tempRoot -and [IO.Path]::GetFileName($work) -eq $box) {
            Remove-Item -LiteralPath $work -Recurse -Force
        }
    }
}

function Expand-IsolatedInstaller {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Installer,
        [Parameter(Mandatory)][string]$Publisher,
        [Parameter(Mandatory)][string]$GuestScript,
        [Parameter(Mandatory)][string[]]$RequiredFiles,
        [Parameter(Mandatory)][string]$Destination
    )
    $ErrorActionPreference = 'Stop'
    if (Test-Path -LiteralPath $Destination) { throw "Destination already exists: $Destination" }
    $parent = (Get-Item -LiteralPath (Split-Path -Parent $Destination)).FullName
    $stage = Join-Path $parent ('.extract-' + [guid]::NewGuid().ToString('N').Substring(0, 12))
    $source = Join-Path $stage 'input'
    $errors = @()
    New-Item -ItemType Directory -Path $source | Out-Null
    try {
        Copy-Item -LiteralPath $Installer -Destination "$source\setup.exe"
        $signature = Get-AuthenticodeSignature -LiteralPath "$source\setup.exe"
        if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.GetNameInfo('SimpleName', $false) -ne $Publisher) {
            throw "Expected a valid installer signed by $Publisher."
        }
        Set-Content -LiteralPath "$source\export.cmd" -Value $GuestScript -Encoding Ascii
        foreach ($name in 'Sandbox', 'Sandboxie') {
            $backend = "Invoke-Installer$name"
            # Never combine a partial export with a second attempt.
            $out = (New-Item -ItemType Directory -Path "$stage\$name").FullName
            try {
                & $backend -Source $source -OutputDir $out
                if (!(Test-Path -LiteralPath "$out\complete" -PathType Leaf)) { throw 'Guest export did not finish.' }
                foreach ($file in $RequiredFiles) {
                    if (!(Test-Path -LiteralPath "$out\app\$file" -PathType Leaf)) { throw "Missing exported file: $file" }
                }
            } catch {
                $errors += "$backend failed: $($_.Exception.Message)"
                continue
            }
            [IO.Directory]::Move("$out\app", $Destination)
            return
        }
        throw (($errors + 'Enable Windows Sandbox with wsb.exe or install Sandboxie Plus (winget install --id Sandboxie.Plus -e --source winget --silent --disable-interactivity). For Sandboxie over SSH, connect a desktop as the same user.') -join [Environment]::NewLine)
    } finally {
        if ([IO.Path]::GetDirectoryName($stage) -eq $parent -and [IO.Path]::GetFileName($stage) -like '.extract-*') {
            Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction Continue
        }
    }
}
