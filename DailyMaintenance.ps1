# Daily System Maintenance Script
# Target Path: C:\ProgramData\SystemMaintenance\DailyMaintenance.ps1
# Log Path: C:\Logs\DailyMaintenance.log

$LogFilePath = "C:\Logs\DailyMaintenance.log"

function Write-Log {
    param (
        [string]$Message,
        [string]$Level = "INFO"
    )
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logLine = "[$timestamp] [$Level] $Message"
    Write-Output $logLine
    try {
        $logDir = Split-Path $LogFilePath
        if (-not (Test-Path $logDir)) {
            New-Item -ItemType Directory -Path $logDir -Force | Out-Null
        }
        Add-Content -Path $LogFilePath -Value $logLine
    } catch {
        Write-Warning "Failed to write to log file: $_"
    }
}

function Get-WingetPath {
    # 1. Prioritize looking in Program Files\WindowsApps (systemwide physical executable for SYSTEM account)
    if (Test-Path "C:\Program Files\WindowsApps") {
        $wingetInWindowsApps = Get-ChildItem -Path "C:\Program Files\WindowsApps" -Filter "winget.exe" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($wingetInWindowsApps) {
            return $wingetInWindowsApps.FullName
        }
    }

    # 2. Check current env PATH
    $cmd = Get-Command winget -ErrorAction SilentlyContinue
    if ($cmd) {
        return $cmd.Source
    }
    
    # 3. Try common user and system AppData paths
    $paths = @(
        "$env:LOCALAPPDATA\Microsoft\WindowsApps\winget.exe",
        "C:\Windows\System32\config\systemprofile\AppData\Local\Microsoft\WindowsApps\winget.exe",
        "C:\Users\ledge\AppData\Local\Microsoft\WindowsApps\winget.exe"
    )
    foreach ($p in $paths) {
        if (Test-Path $p) {
            return $p
        }
    }
    
    return $null
}

function Run-ProcessWithTimeout {
    param (
        [string]$FilePath,
        [string]$ArgumentList,
        [int]$TimeoutMilliseconds = 300000 # 5 minutes default
    )
    
    Write-Log "Running: $FilePath $ArgumentList"
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $FilePath
        $psi.Arguments = $ArgumentList
        $psi.UseShellExecute = $false
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.CreateNoWindow = $true
        
        # Under SYSTEM account, sometimes environment variables need to be set
        if (-not $psi.EnvironmentVariables.ContainsKey("USERPROFILE")) {
            $psi.EnvironmentVariables.Add("USERPROFILE", "C:\Windows\System32\config\systemprofile")
        }
        
        $process = New-Object System.Diagnostics.Process
        $process.StartInfo = $psi
        
        $outputBuilder = New-Object System.Text.StringBuilder
        $errorBuilder = New-Object System.Text.StringBuilder
        
        $outEvent = Register-ObjectEvent -InputObject $process -EventName "OutputDataReceived" -Action {
            if ($EventArgs.Data) { $Event.MessageData.Append($EventArgs.Data + "`n") | Out-Null }
        } -MessageData $outputBuilder
        
        $errEvent = Register-ObjectEvent -InputObject $process -EventName "ErrorDataReceived" -Action {
            if ($EventArgs.Data) { $Event.MessageData.Append($EventArgs.Data + "`n") | Out-Null }
        } -MessageData $errorBuilder
        
        if ($process.Start()) {
            $process.BeginOutputReadLine()
            $process.BeginErrorReadLine()
            
            $exited = $process.WaitForExit($TimeoutMilliseconds)
            if (-not $exited) {
                Write-Log "Process timed out. Terminating..." "WARNING"
                $process.Kill()
                return [PSCustomObject]@{
                    ExitCode = -1
                    Output = $outputBuilder.ToString()
                    Error = $errorBuilder.ToString() + "`n[ERROR] Process timed out and was killed."
                }
            } else {
                $process.WaitForExit() | Out-Null
                return [PSCustomObject]@{
                    ExitCode = $process.ExitCode
                    Output = $outputBuilder.ToString()
                    Error = $errorBuilder.ToString()
                }
            }
        } else {
            Write-Log "Failed to start process: $FilePath" "ERROR"
            return $null
        }
    } catch {
        Write-Log "Exception running process: $_" "ERROR"
        return $null
    } finally {
        if ($outEvent) { Unregister-Event -SourceIdentifier $outEvent.Name -ErrorAction SilentlyContinue }
        if ($errEvent) { Unregister-Event -SourceIdentifier $errEvent.Name -ErrorAction SilentlyContinue }
        if ($process) { $process.Dispose() }
    }
}

Write-Log "========================================"
Write-Log "Starting Daily System Maintenance Pipeline"
Write-Log "Running as: $env:USERNAME"
Write-Log "========================================"

# --- Phase 1: App Updates ---
Write-Log "Checking app updates via winget..."
try {
    $wingetPath = Get-WingetPath
    if ($wingetPath) {
        Write-Log "Using winget path: $wingetPath"
        # --include-unknown flag ensures update matching for manually installed apps
        $result = Run-ProcessWithTimeout -FilePath $wingetPath -ArgumentList "upgrade --all --include-unknown --silent --accept-package-agreements --accept-source-agreements"
        if ($result) {
            Write-Log "winget upgrade completed with exit code: $($result.ExitCode)"
            if ($result.Output) { Write-Log "winget Output: $($result.Output.Trim())" }
            if ($result.Error) { Write-Log "winget Error: $($result.Error.Trim())" "WARNING" }
        }
    } else {
        Write-Log "winget.exe not found on the system." "WARNING"
    }
} catch {
    Write-Log "Error running App Updates: $_" "ERROR"
}

# --- Phase 2: OS & Driver Updates ---
Write-Log "Checking Windows Updates (native COM API)..."
try {
    $updateSession = New-Object -ComObject Microsoft.Update.Session
    $updateSearcher = $updateSession.CreateUpdateSearcher()
    Write-Log "Searching for pending updates..."
    $searchResult = $updateSearcher.Search("IsInstalled=0 and Type='Software' and IsHidden=0")
    Write-Log "Found $($searchResult.Updates.Count) pending updates."
    
    if ($searchResult.Updates.Count -gt 0) {
        $updatesToDownload = New-Object -ComObject Microsoft.Update.UpdateColl
        foreach ($update in $searchResult.Updates) {
            $updatesToDownload.Add($update) | Out-Null
        }
        
        Write-Log "Downloading updates..."
        $downloader = $updateSession.CreateUpdateDownloader()
        $downloader.Updates = $updatesToDownload
        $downloadResult = $downloader.Download()
        Write-Log "Download completed. Result Code: $($downloadResult.ResultCode)"
        
        $updatesToInstall = New-Object -ComObject Microsoft.Update.UpdateColl
        foreach ($update in $searchResult.Updates) {
            if ($update.IsDownloaded) {
                $updatesToInstall.Add($update) | Out-Null
            }
        }
        
        if ($updatesToInstall.Count -gt 0) {
            Write-Log "Installing $($updatesToInstall.Count) updates..."
            $installer = $updateSession.CreateUpdateInstaller()
            $installer.Updates = $updatesToInstall
            $installResult = $installer.Install()
            Write-Log "Installation completed. Result Code: $($installResult.ResultCode)"
            Write-Log "Reboot required: $($installResult.RebootRequired)"
        } else {
            Write-Log "No updates downloaded successfully or ready for install."
        }
    } else {
        Write-Log "No pending Windows Updates."
    }
} catch {
    Write-Log "Error running OS Updates: $_" "ERROR"
}

Write-Log "Daily System Maintenance Pipeline completed."
Write-Log "========================================"
