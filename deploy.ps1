# Deployment script for Windows Daily System Maintenance Pipeline
# Path: deploy.ps1

$scriptName = "DailyMaintenance.ps1"
$scriptPath = Join-Path $PSScriptRoot $scriptName
$targetDir = "C:\ProgramData\SystemMaintenance"
$targetPath = Join-Path $targetDir $scriptName

Write-Host "--- Starting System Maintenance Deployment ---"

# 1. Check elevation
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Error "This script must be run from an elevated PowerShell console (Run as Administrator)."
    exit 1
}

# 2. Verify source script exists
if (-not (Test-Path $scriptPath)) {
    Write-Error "Source maintenance script not found at: $scriptPath"
    exit 1
}

# 3. Create target directory and copy script
if (-not (Test-Path $targetDir)) {
    Write-Host "Creating target directory: $targetDir"
    New-Item -ItemType Directory -Path $targetDir -Force | Out-Null
}
Write-Host "Copying maintenance script to $targetPath"
Copy-Item -Path $scriptPath -Destination $targetPath -Force

# 4. Create scheduled task
Write-Host "Registering Scheduled Task 'DailySystemMaintenance'..."
$trigger = New-ScheduledTaskTrigger -Daily -At 5:00AM
$action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File C:\ProgramData\SystemMaintenance\DailyMaintenance.ps1"
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -WakeToRun
$principal = New-ScheduledTaskPrincipal -UserId "NT AUTHORITY\SYSTEM" -LogonType ServiceAccount -RunLevel Highest

# Unregister if it already exists to avoid conflicts
if (Get-ScheduledTask -TaskName "DailySystemMaintenance" -ErrorAction SilentlyContinue) {
    Write-Host "Removing existing scheduled task..."
    Unregister-ScheduledTask -TaskName "DailySystemMaintenance" -Confirm:$false
}

Register-ScheduledTask -TaskName "DailySystemMaintenance" -Trigger $trigger -Action $action -Settings $settings -Principal $principal -Force | Out-Null
Write-Host "Scheduled Task registered successfully."

Write-Host "--- System Maintenance Deployment Finished ---"
