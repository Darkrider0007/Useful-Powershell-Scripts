# Laptop Health Report

## Description

This repository contains a PowerShell script, Laptop_Health_Report.ps1, that collects basic health and diagnostics information from a Windows laptop (hardware, disk, battery, system info, installed updates, etc.) and outputs a report.

## Prerequisites

- Windows 10/11 or Windows Server with PowerShell
- Permission to run scripts on the machine

## Running the script

1. Open PowerShell and change to the directory containing the script:

```powershell
cd "C:\Users\<your-user>\Desktop\New folder"
```

1. If your execution policy prevents running scripts, run (temporarily) to bypass:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
```

1. Execute the script:

```powershell
.\Laptop_Health_Report.ps1
```

Or run directly with an execution-policy bypass in one command:

```powershell
powershell -ExecutionPolicy Bypass -File .\Laptop_Health_Report.ps1
```

## Output

The script will print collected information to the console and may write one or more report files (check the script for exact output file names and locations).

## Notes

- Review the script before running—ensure it meets your security requirements.
- To run regularly, create a scheduled task that runs the script under the desired account.
