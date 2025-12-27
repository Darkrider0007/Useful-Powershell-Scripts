
# Useful PowerShell Scripts

Collection of small, day-to-day Windows PowerShell scripts for quick system tasks and troubleshooting.

## Contents

- Laptop Health Report: scripts to collect and report basic laptop health and diagnostics.

### Included

- [Laptop Health Report](Laptop%20Health%20Report)
  - `Laptop_Health_Report.ps1` — gathers system information, disk, battery and basic diagnostics. See [Laptop Health Report/Laptop_Health_Report.ps1](Laptop%20Health%20Report/Laptop_Health_Report.ps1) for details.

Usage
Run scripts in an elevated PowerShell session when required. Example:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.
"Laptop Health Report\Laptop_Health_Report.ps1"
```
