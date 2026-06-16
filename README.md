# Windows Daily System Maintenance Pipeline

An automated, robust, and lightweight PowerShell pipeline designed to keep your Windows operating system, Microsoft Store applications, and desktop software fully up-to-date. 

The pipeline runs silently in the background every day at 5:00 AM under the `NT AUTHORITY\SYSTEM` account. It is fully self-contained and does not require external modules or manual intervention.

---

## Features

- 🔄 **App Updates (`winget`)**: Automatically scans and upgrades applications from the Windows Package Manager (winget) and the Microsoft Store. Includes the `--include-unknown` flag to match and update manually installed programs.
- 💻 **Native OS Updates (WUA COM API)**: Directly interfaces with the Windows Update Agent COM API to query, download, and install pending operating system updates natively. No external modules like `PSWindowsUpdate` required.
- 🕒 **Task Scheduler Automation**: Automatically schedules a daily execution trigger at 5:00 AM. Configured to **wake the computer to run** and **run on battery power** if needed.
- 🛡️ **Anti-Hang Protection**: Implements custom process monitoring with automatic timeouts (defaults to 5 minutes) to ensure that buggy or slow third-party installers never hang the script indefinitely.
- 📋 **Robust Logging & Telemetry**: Captures detailed, timestamped steps and process exit codes, logging everything to a dedicated log file at `C:\Logs\DailyMaintenance.log`.

---

## Deployment Instructions

### Prerequisites
- Windows 10 / 11 or Windows Server.
- Windows Package Manager (`winget`) installed (included by default on modern Windows).

### Step 1: Download or Clone the Repository
Download this folder or clone the repository to your local machine:
```bash
git clone https://github.com/yourusername/win-system-maintenance.git
cd win-system-maintenance
```

### Step 2: Run the Deployment Script
1. Open **PowerShell** as **Administrator** (Right-click -> *Run as Administrator*).
2. Navigate to the folder where the repository files are located.
3. Run the deployment script:
   ```powershell
   Set-ExecutionPolicy Bypass -Scope Process -Force
   .\deploy.ps1
   ```

The script will:
1. Create a secure administrative directory at `C:\ProgramData\SystemMaintenance`.
2. Copy `DailyMaintenance.ps1` to the directory.
3. Register the `DailySystemMaintenance` Scheduled Task with the required system privileges and triggers.

---

## Verification & Testing

You don't have to wait until 5:00 AM to verify that the pipeline works. You can trigger a live test flight immediately.

### 1. Trigger the Test Flight
In an elevated PowerShell terminal, run:
```powershell
Start-ScheduledTask -TaskName "DailySystemMaintenance"
```

### 2. Monitor Live Logs
Open a PowerShell terminal and stream the execution log:
```powershell
Get-Content -Path "C:\Logs\DailyMaintenance.log" -Wait
```

You should see logs outputting similar to:
```text
[2026-06-16 15:59:31] [INFO] ========================================
[2026-06-16 15:59:31] [INFO] Starting Daily System Maintenance Pipeline
[2026-06-16 15:59:31] [INFO] Running as: SYSTEM
[2026-06-16 15:59:31] [INFO] ========================================
[2026-06-16 15:59:31] [INFO] Checking app updates via winget...
[2026-06-16 15:59:32] [INFO] Using winget path: C:\Program Files\WindowsApps\Microsoft.DesktopAppInstaller_...
[2026-06-16 16:02:09] [INFO] winget upgrade completed with exit code: 0
[2026-06-16 16:02:09] [INFO] Checking Windows Updates (native COM API)...
[2026-06-16 16:02:10] [INFO] Searching for pending updates...
[2026-06-16 16:02:38] [INFO] Found 1 pending updates.
[2026-06-16 16:02:38] [INFO] Downloading updates...
[2026-06-16 16:04:43] [INFO] Download completed. Result Code: 2
[2026-06-16 16:04:43] [INFO] Installing 1 updates...
[2026-06-16 16:05:31] [INFO] Installation completed. Result Code: 2
[2026-06-16 16:05:31] [INFO] Daily System Maintenance Pipeline completed.
[2026-06-16 16:05:31] [INFO] ========================================
```

---

## File Directory Map

- **Active Maintenance Script:** `C:\ProgramData\SystemMaintenance\DailyMaintenance.ps1`
- **Telemetry Log Output:** `C:\Logs\DailyMaintenance.log`
- **Windows Task Scheduler Node:** `\DailySystemMaintenance`

---

## Uninstallation

If you wish to remove the pipeline and task entirely, run these commands in an elevated PowerShell prompt:

```powershell
# Unregister Scheduled Task
Unregister-ScheduledTask -TaskName "DailySystemMaintenance" -Confirm:$false

# Clean up Administrative Files
Remove-Item -Path "C:\ProgramData\SystemMaintenance" -Recurse -Force
Remove-Item -Path "C:\Logs\DailyMaintenance.log" -ErrorAction SilentlyContinue
```

---

## License
This project is open-source and available under the [MIT License](LICENSE).
