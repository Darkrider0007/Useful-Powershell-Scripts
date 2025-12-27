# ==========================================================
# Interactive Laptop Health Report Generator
# ==========================================================

Clear-Host

# ---------- COLORS ----------
$OK = "Green"
$INFO = "Black"
$WARN = "Yellow"
$ERR = "Red"

function Step($msg) {
    Write-Host "[INFO] $msg" -ForegroundColor $INFO
}

function Success($msg) {
    Write-Host "[OK]   $msg" -ForegroundColor $OK
}

function Warn($msg) {
    Write-Host "[WARN] $msg" -ForegroundColor $WARN
}

# Helper: run a job and keep the console responsive with a progress indicator
function Show-AsciiProgress {
    param(
        [string]$Activity,
        [int]$Percent
    )

    $barWidth = 30
    $filled   = [math]::Floor(($Percent / 100) * $barWidth)
    $empty    = $barWidth - $filled

    $bar = ('=' * $filled) + (' ' * $empty)

    Write-Host -NoNewline "`r[$bar] $Percent% - $Activity"
    if ($Percent -ge 100) {
        Write-Host ""
    }
}

# ---------- WELCOME MESSAGE ----------
Write-Host "==========================================" -ForegroundColor $INFO
Write-Host "     Laptop Health Report Generator      " -ForegroundColor $INFO
Write-Host "==========================================" -ForegroundColor $INFO
Write-Host "`nThis script will analyze your laptop's hardware and generate a health report." -ForegroundColor $INFO
Write-Host "The report will help you assess the condition of your laptop, especially useful when buying/selling." -ForegroundColor $INFO
Write-Host "`nPress Ctrl+C to abort at any time.`n" -ForegroundColor $WARN
Start-Sleep 2

# ---------- EXECUTION POLICY ----------
Show-AsciiProgress -Activity "Initializing (Setting execution policy)" -Percent 5
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned -Force
Success "Execution policy set (CurrentUser to RemoteSigned)"
Start-Sleep 1

# ---------- REPORT PATH ----------
$ReportPath = "$PWD\Laptop_Health_Report_$env:COMPUTERNAME.html"
$Date = Get-Date -Format "dd-MMM-yyyy HH:mm"

# ---------- DATA COLLECTION (async for responsive UI) ----------
Show-AsciiProgress -Activity "Preparing data collection" -Percent 10

# Helper: wait for a background job while keeping UI responsive
function Wait-JobResponsive {
    param(
        [Parameter(Mandatory=$true)] $Job,
        [string]$Activity = "Waiting",
        [int]$StartPercent = 10,
        [int]$EndPercent = 90,
        [int]$StepMs = 200
    )

    $pct = $StartPercent
    while ($true) {
        $state = (Get-Job -Id $Job.Id -ErrorAction SilentlyContinue).State
        if ($state -eq 'Completed' -or $state -eq 'Failed' -or $state -eq 'Stopped') { break }
        Show-AsciiProgress -Activity $Activity -Percent $pct
        Start-Sleep -Milliseconds $StepMs
        $pct += 3
        if ($pct -gt $EndPercent) { $pct = $StartPercent }
    }

    Show-AsciiProgress -Activity $Activity -Percent $EndPercent
    try {
        $result = Receive-Job -Job $Job -ErrorAction Stop
        Remove-Job -Job $Job -Force -ErrorAction SilentlyContinue
        return $result
    } catch {
        Remove-Job -Job $Job -Force -ErrorAction SilentlyContinue
        return $null
    }
}

# Start background jobs for each data set
$sysJob     = Start-Job -ScriptBlock { Get-CimInstance Win32_ComputerSystem }
$osJob      = Start-Job -ScriptBlock { Get-CimInstance Win32_OperatingSystem }
$cpuJob     = Start-Job -ScriptBlock { Get-CimInstance Win32_Processor }
$boardJob   = Start-Job -ScriptBlock { Get-CimInstance Win32_BaseBoard }
$biosJob    = Start-Job -ScriptBlock { Get-CimInstance Win32_BIOS }
$ramJob     = Start-Job -ScriptBlock { Get-CimInstance Win32_PhysicalMemory }
$volumesJob = Start-Job -ScriptBlock { Get-Volume | Where-Object DriveLetter }
$batteryJob = Start-Job -ScriptBlock { Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue }
$netJob     = Start-Job -ScriptBlock { Get-NetAdapter | Where-Object { $_.Status -eq 'Up' -or $_.MediaConnectionState -eq 'Disconnected' } }
$winsatJob  = Start-Job -ScriptBlock { Get-CimInstance Win32_WinSAT -ErrorAction SilentlyContinue }
$diskJob = Start-Job -ScriptBlock {
    $physical = Get-PhysicalDisk
    $wmiDisks = Get-CimInstance Win32_DiskDrive

    foreach ($pd in $physical) {
        $wmi = $wmiDisks | Where-Object {
            $_.SerialNumber -and $pd.SerialNumber -and
            ($_.SerialNumber.Trim() -eq $pd.SerialNumber.Trim())
        }

        [PSCustomObject]@{
            Name         = $pd.FriendlyName
            Manufacturer = $pd.Manufacturer
            Model        = $wmi.Model
            SerialNumber = $pd.SerialNumber
            Type         = $pd.MediaType
            BusType      = $pd.BusType
            Firmware     = $wmi.FirmwareRevision
            Health       = $pd.HealthStatus
            SizeGB       = [math]::Round($pd.Size / 1GB, 2)
        }
    }
}

# Poll each job with a responsive progress indicator and collect results
$System      = Wait-JobResponsive $sysJob     "Collecting system and OS information..." 15 25
$OS          = Wait-JobResponsive $osJob      "Collecting system and OS information..." 25 30
$CPU         = Wait-JobResponsive $cpuJob     "Collecting CPU, BIOS, Motherboard..." 30 40
$Board       = Wait-JobResponsive $boardJob   "Collecting CPU, BIOS, Motherboard..." 40 45
$BIOS        = Wait-JobResponsive $biosJob    "Collecting CPU, BIOS, Motherboard..." 45 48
$RAM         = Wait-JobResponsive $ramJob     "Collecting RAM information..." 48 58
$TotalRAMGB  = if ($RAM) { [math]::Round(($RAM | Measure-Object Capacity -Sum).Sum / 1GB, 2) } else { 0 }

# Additional detailed memory and OS memory queries requested
# Use the explicit CIM queries and select the requested fields
$RAMInfo = Get-CimInstance Win32_PhysicalMemory | Select-Object Manufacturer, PartNumber, Capacity, Speed, SerialNumber
$OSMem = Get-CimInstance Win32_OperatingSystem | Select-Object TotalVisibleMemorySize, FreePhysicalMemory
$MemArray = Get-CimInstance Win32_PhysicalMemoryArray | Select-Object MemoryDevices

# Convert OS memory values (returned in KB) to GB for display
$OS_TotalVisibleMemoryGB = if ($OSMem -and $OSMem.TotalVisibleMemorySize) { [math]::Round($OSMem.TotalVisibleMemorySize / 1MB, 2) } else { 0 }
$OS_FreePhysicalGB = if ($OSMem -and $OSMem.FreePhysicalMemory) { [math]::Round($OSMem.FreePhysicalMemory / 1MB, 2) } else { 0 }
$MemoryDeviceCount = if ($MemArray -and $MemArray.MemoryDevices) { $MemArray.MemoryDevices } else { $null }
$Volumes     = Wait-JobResponsive $volumesJob "Collecting storage details..." 58 62
$Disks = Wait-JobResponsive $diskJob "Collecting disk (SSD/HDD) details..." 62 68
$Battery     = Wait-JobResponsive $batteryJob "Checking battery health..." 68 74
$NetAdapters = Wait-JobResponsive $netJob     "Collecting network adapter information..." 74 80
$WinSAT      = Wait-JobResponsive $winsatJob  "Running Windows performance assessment..." 80 88

Success "All system data collected successfully"

# ---------- HTML REPORT ----------
# Generate Windows battery report (powercfg) and save alongside HTML report
Step "Generating Windows battery report (powercfg)..."
$BatteryReportPath = "$PWD\battery-report.html"
try {
    & powercfg /batteryreport /output "$BatteryReportPath" 2>$null
    Success "Battery report generated at $BatteryReportPath"
} catch {
    Warn "Could not generate battery report."
}

# ---------- PARSE BATTERY REPORT FOR HEALTH ----------
$BatteryHTML = Get-Content $BatteryReportPath -Raw

# Extract Design Capacity (mWh)
if ($BatteryHTML -match '<span class="label">DESIGN CAPACITY</span></td><td>\s*([\d,]+)\s*mWh') {
    $DesignCapacity = [int]($matches[1] -replace ',', '')
} else {
    $DesignCapacity = $null
}

# Extract Full Charge Capacity (mWh)
if ($BatteryHTML -match '<span class="label">FULL CHARGE CAPACITY</span></td><td>\s*([\d,]+)\s*mWh') {
    $FullChargeCapacity = [int]($matches[1] -replace ',', '')
} else {
    $FullChargeCapacity = $null
}

# Calculate battery health %
if ($DesignCapacity -and $FullChargeCapacity) {
    $BatteryHealth = [math]::Round(($FullChargeCapacity / $DesignCapacity) * 100, 0)
} else {
    $BatteryHealth = "N/A"
}

Show-AsciiProgress -Activity "Generating HTML report" -Percent 90

Step "Generating user-friendly report..."

# Simple HTML template for the report
$HTML = @"
<!DOCTYPE html>
<html>
<head>
<title>Laptop Health Report</title>
<style>
body {
    font-family: Segoe UI, Arial;
    background: #f5f7fa;
    padding: 20px;
}
h1 { color: #2c3e50; }
h2 {
    background: #34495e;
    color: white;
    padding: 8px;
}
table {
    width: 100%;
    border-collapse: collapse;
    margin-bottom: 20px;
    background: white;
}
th, td {
    border: 1px solid #ccc;
    padding: 8px;
    text-align: left;
}
th { background: #ecf0f1; }
.good { color: green; font-weight: bold; }
.warn { color: orange; font-weight: bold; }
.bad  { color: red; font-weight: bold; }
a { text-decoration: none; font-weight: bold; color: #2980b9; }
</style>
</head>

<body>

<h1>Laptop Health Report</h1>
<p><b>Generated:</b> $Date</p>

<h2>Overall System</h2>
<table>
<tr><th>Manufacturer</th><td>$($System.Manufacturer)</td></tr>
<tr><th>Model</th><td>$($System.Model)</td></tr>
<tr><th>System Type</th><td>$($System.SystemType)</td></tr>
<tr><th>Domain</th><td>$($System.Domain)</td></tr>
<tr><th>Workgroup</th><td>$($System.Workgroup)</td></tr>
<tr><th>Total Installed RAM</th><td>$TotalRAMGB GB</td></tr>
<tr><th>Total Visible Memory (OS)</th><td>$OS_TotalVisibleMemoryGB GB</td></tr>
<tr><th>Free Physical Memory (OS)</th><td>$OS_FreePhysicalGB GB</td></tr>
<tr><th>Memory Slots</th><td>$MemoryDeviceCount</td></tr>
<tr><th>Available Memory Slots</th><td>$(if ($MemoryDeviceCount -and $RAM) { $MemoryDeviceCount - ($RAM | Measure-Object).Count } else { "N/A" })</td></tr>
<tr><th>System SKU</th><td>$($System.SystemSKUNumber)</td></tr>
<tr><th>System Serial Number</th><td>$($System.IdentifyingNumber)</td></tr>
<tr><th>System Status</th><td>$($System.Status)</td></tr>
</table>

<h2>Operating System</h2>
<table>
<tr><th>Windows</th><td>$($OS.Caption)</td></tr>
<tr><th>Version</th><td>$($OS.Version)</td></tr>
<tr><th>Build Number</th><td>$($OS.BuildNumber)</td></tr>
<tr><th>OS Architecture</th><td>$($OS.OSArchitecture)</td></tr>
<tr><th>Serial Number</th><td>$($OS.SerialNumber)</td></tr>
<tr><th>Installation Date</th><td>$((Get-Date $OS.InstallDate).ToString("dd-MMM-yyyy"))</td></tr>
<tr><th>Last Boot Up Time</th><td>$((Get-Date $OS.LastBootUpTime).ToString("dd-MMM-yyyy HH:mm"))</td></tr>
<tr><th>Registered User</th><td>$($OS.RegisteredUser)</td></tr>
<tr><th>Product ID</th><td>$($OS.SerialNumber)</td></tr>
<tr><th>System Directory</th><td>$($OS.SystemDirectory)</td></tr>
<tr><th>Windows Directory</th><td>$($OS.WindowsDirectory)</td></tr>
<tr><th>Locale</th><td>$($OS.Locale)</td></tr>
<tr><th>Time Zone</th><td>$($OS.CurrentTimeZone)</td></tr>
<tr><th>OS Boot Device</th><td>$($OS.BootDevice)</td></tr>
<tr><th>OS Build Type</th><td>$($OS.BuildType)</td></tr>
<tr><th>OS Code Set</th><td>$($OS.CodeSet)</td></tr>
<tr><th>OS Country Code</th><td>$($OS.CountryCode)</td></tr>
<tr><th>OS Current Language</th><td>$($OS.CurrentLanguage)</td></tr>
<tr><th>OS MUILanguages</th><td>$($OS.MUILanguages -join ', ')</td></tr>
<tr><th>OS Product Type</th><td>$($OS.ProductType)</td></tr>
<tr><th>OS Suite Mask</th><td>$($OS.SuiteMask)</td></tr>
<tr><th>OS Organization</th><td>$($OS.Organization)</td></tr>
</table>

<h2>CPU Information</h2>
<table>
<tr><th>Name</th><td>$($CPU.Name)</td></tr>
<tr><th>Manufacturer</th><td>$($CPU.Manufacturer)</td></tr>
<tr><th>Manufacturer ID</th><td>$($CPU.ManufacturerId)</td></tr>
<tr><th>Processor ID</th><td>$($CPU.ProcessorId)</td></tr>
<tr><th>Caption</th><td>$($CPU.Caption) MHz</td></tr>
<tr><th>Architecture</th><td>$($CPU.Architecture)</td></tr>
<tr><th>Address Width</th><td>$($CPU.AddressWidth) bit</td></tr>
<tr><th>Current Clock Speed</th><td>$($CPU.CurrentClockSpeed) MHz</td></tr>
<tr><th>Load Percentage</th><td>$($CPU.LoadPercentage)%</td></tr>
<tr><th>Voltage</th><td>$($CPU.CurrentVoltage / 10) V</td></tr>
<tr><th>Socket</th><td>$($CPU.SocketDesignation)</td></tr>
<tr><th>Status</th><td>$($CPU.Status)</td></tr>
<tr><th>Threads</th><td>$($CPU.ThreadCount)</td></tr>
<tr><th>Cores</th><td>$($CPU.NumberOfCores)</td></tr>
<tr><th>Logical Processors</th><td>$($CPU.NumberOfLogicalProcessors)</td></tr>
<tr><th>Max Clock Speed</th><td>$($CPU.MaxClockSpeed) MHz</td></tr>
</table>

<h2>RAM Details</h2>
<table>
<tr>
<th>Slot</th>
<th>Manufacturer</th>
<th>Part Number</th>
<th>Capacity (GB)</th>
<th>Speed (MHz)</th>
<th>Serial Number</th>
</tr>
$(foreach ($R in $RAMInfo) {
"<tr>
<td>Slot $([array]::IndexOf($RAMInfo, $R) + 1)</td>
<td>$($R.Manufacturer)</td>
<td>$($R.PartNumber)</td>
<td>$([math]::Round($R.Capacity / 1GB, 2))</td>
<td>$($R.Speed)</td>
<td>$($R.SerialNumber)</td>
</tr>"
})
</table>

<h2>Physical Storage (SSD / HDD)</h2>
<table>
<tr>
<th>Name</th>
<th>Manufacturer</th>
<th>Model</th>
<th>Type</th>
<th>Bus</th>
<th>Firmware</th>
<th>Health</th>
<th>Size (GB)</th>
</tr>

$(foreach ($D in $Disks) {
$HealthClass = if ($D.Health -eq 'Healthy') { 'good' } else { 'warn' }
"
<tr>
<td>$($D.Name)</td>
<td>$($D.Manufacturer)</td>
<td>$($D.Model)</td>
<td>$($D.Type)</td>
<td>$($D.BusType)</td>
<td>$($D.Firmware)</td>
<td class='$HealthClass'>$($D.Health)</td>
<td>$($D.SizeGB)</td>
</tr>
"
})
</table>

<table>
<tr>
<th>Drive</th>
<th>Total Size (GB)</th>
<th>Free Space (GB)</th>
<th>File System</th>
</tr>
$(foreach ($V in $Volumes) {
"<tr>
<td>$($V.DriveLetter):</td>
<td>$([math]::Round($V.Size / 1GB, 2))</td>
<td>$([math]::Round($V.SizeRemaining / 1GB, 2))</td>
<td>$($V.FileSystem)</td>
</tr>"
})
</table>

<h2>Motherboard & BIOS</h2>
<table>
<tr><th>Motherboard</th><td>$($Board.Manufacturer) - $($Board.Product)</td></tr>
<tr><th>Serial Number</th><td>$($Board.SerialNumber)</td></tr>
<tr><th>BIOS Manufacturer</th><td>$($BIOS.Manufacturer)</td></tr>
<tr><th>BIOS Release Date</th><td>$((Get-Date $BIOS.ReleaseDate).ToString("dd-MMM-yyyy"))</td></tr>
<tr><th>BIOS Serial Number</th><td>$($BIOS.SerialNumber)</td></tr>
<tr><th>BIOS SMBIOS Version</th><td>$($BIOS.SMBIOSMajorVersion).$($BIOS.SMBIOSMinorVersion)</td></tr>
<tr><th>BIOS Version</th><td>$($BIOS.SMBIOSBIOSVersion)</td></tr>
</table>

<h2>Battery Health</h2>
<table>
$(if ($Battery) {
$HealthClass = if ($BatteryHealth -ge 80) { "good" } elseif ($BatteryHealth -ge 60) { "warn" } else { "bad" }
"
<tr><th>Status</th><td>$($Battery.Status)</td></tr>
<tr><th>Current Charge</th><td>$($Battery.EstimatedChargeRemaining)%</td></tr>
<tr><th>Battery Health</th><td class='$HealthClass'>$BatteryHealth%</td></tr>
<tr><th>Design Capacity</th><td>$($DesignCapacity) mWh</td></tr>
<tr><th>Full Charge Capacity</th><td>$($FullChargeCapacity) mWh</td></tr>
<tr>
<th>Detailed Battery Report</th>
<td><a href='battery-report.html' target='_blank'>Open Detailed Battery Report</a></td>
</tr>
"
} else {
"<tr><td colspan='2'>Battery information not available (Desktop PC)</td></tr>"
})
</table>

<h2>Network Adapters</h2>
<table>
<tr>
<th>Name</th>
<th>Status</th>
<th>Link Speed</th>
<th>MAC Address</th>
<th>IPv4 Address</th>
<th>IPv6 Address</th>
</tr>
$(foreach ($Adapter in $NetAdapters) {
$NetConfig = Get-NetIPConfiguration -InterfaceIndex $Adapter.InterfaceIndex -ErrorAction SilentlyContinue
$IPv4 = if ($NetConfig.IPv4Address) { ($NetConfig.IPv4Address | Select-Object -First 1).IPAddress } else { "N/A" }
$IPv6 = if ($NetConfig.IPv6Address) { ($NetConfig.IPv6Address | Select-Object -First 1).IPAddress } else { "N/A" }
$LinkSpeed = if ($Adapter.LinkSpeed) { $Adapter.LinkSpeed } else { "N/A" }
"
<tr>
<td>$($Adapter.Name)</td>
<td>$($Adapter.Status)</td>
<td>$LinkSpeed</td>
<td>$($Adapter.MacAddress)</td>
<td>$IPv4</td>
<td>$IPv6</td>
</tr>
"
})
</table>

<h2>Windows Performance (WinSAT)</h2>
<table>
<tr><th>CPU Score</th><td>$($WinSAT.CPUScore)</td></tr>
<tr><th>Memory Score</th><td>$($WinSAT.MemoryScore)</td></tr>
<tr><th>Graphics Score</th><td>$($WinSAT.GraphicsScore)</td></tr>
<tr><th>Disk Score</th><td>$($WinSAT.DiskScore)</td></tr>
<tr><th>Gaming Graphics Score</th><td>$($WinSAT.D3DScore)</td></tr>
<tr><th>Overall Score</th><td>$($WinSAT.WinSPRLevel)</td></tr>
<tr><th>Assessment Status</th><td>$($WinSAT.Status)</td></tr>
</table>

<p><b>Buyer Tip:</b> Avoid systems with battery health below 60%, low disk score, or very low free storage.</p>

</body>
</html>
"@


$HTML | Out-File -Encoding UTF8 $ReportPath

Show-AsciiProgress -Activity "Completed" -Percent 100
Success "Report generated successfully!"
Write-Host "Saved at: $ReportPath" -ForegroundColor $OK

# ---------- OPEN REPORT IN BROWSER ----------
Write-Host "`nAttempting to open report in browser..." -ForegroundColor $INFO
Start-Sleep 1

try {
    Start-Process $ReportPath -ErrorAction Stop
    Success "Report opened in default browser!"
} catch {
    Warn "Could not open report automatically."
    Write-Host "`nClick the link below to open the report:" -ForegroundColor $WARN
    Write-Host "file:///$($ReportPath -replace '\\', '/')" -ForegroundColor Cyan
    Write-Host "`nOr navigate to: $ReportPath" -ForegroundColor $INFO
}


# ==========================================================
# END OF SCRIPT
# ==========================================================