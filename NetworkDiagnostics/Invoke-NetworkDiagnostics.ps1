<#
.SYNOPSIS
    Network Diagnostics Tool - Comprehensive network path analysis between source and destination.

.DESCRIPTION
    This tool performs a full suite of network diagnostics to identify bottlenecks and
    deficiencies between a source system and a network destination. All parameters are
    collected interactively with no default values or assumptions.

    Tests performed:
    - Physical/Virtual machine detection (with hypervisor and vSwitch analysis for VMs)
    - Network path discovery (traceroute)
    - DNS resolution testing (forward and reverse lookups)
    - Latency and packet loss measurement (ICMP ping with jitter/stddev)
    - Path MTU discovery
    - TCP port connectivity (with TLS handshake and banner grab)
    - Throughput testing (single large zeroed files and multiple small random files)
    - Network interface analysis (NIC details, statistics, routing)

    Output is an interactive HTML report with tabbed sections, Chart.js graphs,
    and PDF export support via print-to-PDF.

.EXAMPLE
    .\Invoke-NetworkDiagnostics.ps1

    Runs the tool interactively, prompting for all required parameters.

.EXAMPLE
    .\Invoke-NetworkDiagnostics.ps1 -ConfigFile "C:\config\params.json"

    Runs the tool using a pre-configured JSON parameter file (skips interactive prompts).

.NOTES
    Requires: PowerShell 5.1+ or PowerShell 7+
    Recommended: Run as Administrator for full NIC/routing diagnostics
    Author: Network Diagnostics Tool
    Version: 1.0.0
#>

[CmdletBinding()]
param(
    [Parameter()]
    [string]$ConfigFile
)

$ErrorActionPreference = "Continue"
$ProgressPreference = "SilentlyContinue"

# Determine script root
$scriptRoot = $PSScriptRoot
if (-not $scriptRoot) {
    $scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
}

# Import modules
$modulePath = Join-Path $scriptRoot "Modules"

Write-Host ""
Write-Host "  _   _      _    ____  _             " -ForegroundColor Cyan
Write-Host " | \ | | ___| |_ |  _ \(_) __ _  __ _ " -ForegroundColor Cyan
Write-Host " |  \| |/ _ \ __|| | | | |/ _`` |/ _`` |" -ForegroundColor Cyan
Write-Host " | |\  |  __/ |_ | |_| | | (_| | (_| |" -ForegroundColor Cyan
Write-Host " |_| \_|\___|\__||____/|_|\__,_|\__, |" -ForegroundColor Cyan
Write-Host "                                |___/ " -ForegroundColor Cyan
Write-Host "  Network Diagnostics Tool v1.0.0" -ForegroundColor Gray
Write-Host ""

# Import all modules
$modules = @(
    "ParameterCollection",
    "VirtualizationDiagnostics",
    "NetworkPathDiscovery",
    "DNSDiagnostics",
    "LatencyDiagnostics",
    "MTUDiagnostics",
    "TCPDiagnostics",
    "ThroughputTesting",
    "ReportGenerator"
)

foreach ($mod in $modules) {
    $modFile = Join-Path $modulePath "$mod.psm1"
    if (Test-Path $modFile) {
        Import-Module $modFile -Force -DisableNameChecking
        Write-Host "  [OK] Loaded module: $mod" -ForegroundColor DarkGray
    }
    else {
        Write-Host "  [ERROR] Module not found: $modFile" -ForegroundColor Red
        exit 1
    }
}

Write-Host ""

# ============================================================
# Phase 1: Parameter Collection
# ============================================================

if ($ConfigFile -and (Test-Path $ConfigFile)) {
    Write-Host "Loading parameters from config file: $ConfigFile" -ForegroundColor Yellow
    try {
        $params = Get-Content $ConfigFile -Raw | ConvertFrom-Json -AsHashtable
        Write-Host "Parameters loaded successfully." -ForegroundColor Green
    }
    catch {
        Write-Host "[ERROR] Failed to load config file: $_" -ForegroundColor Red
        exit 1
    }
}
else {
    $params = Get-DiagnosticParameters
}

# ============================================================
# Phase 2: Run Diagnostics
# ============================================================

$allResults = @{}

Write-Host ""
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "       Running Network Diagnostics Suite                     " -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host ""

$overallStart = Get-Date

# 2.1 Virtualization Analysis
Write-Host "Step 1/8: Virtualization Analysis" -ForegroundColor Yellow
$allResults.Virtualization = Invoke-VirtualizationDiagnostics `
    -MachineType $params.SourceMachineType `
    -VirtualizationInfo $params.VirtualizationInfo
Write-Host ""

# 2.2 Network Path Discovery (Traceroute)
Write-Host "Step 2/8: Network Path Discovery" -ForegroundColor Yellow
$allResults.Traceroute = Invoke-NetworkPathDiscovery `
    -DestinationIP $params.DestinationIP `
    -MaxHops $params.TracerouteMaxHops `
    -TimeoutMs $params.TracerouteTimeout
Write-Host ""

# 2.3 Network Interface Info
Write-Host "Step 3/8: Network Interface Analysis" -ForegroundColor Yellow
$allResults.NIC = Get-NetworkInterfaceInfo -InterfaceName $params.SourceNICName
$allResults.Routing = Get-RoutingInfo -DestinationIP $params.DestinationIP
Write-Host ""

# 2.4 DNS Diagnostics
Write-Host "Step 4/8: DNS Diagnostics" -ForegroundColor Yellow
$allResults.DNS = Invoke-DNSDiagnostics `
    -DNSServers $params.DNSServers `
    -LookupNames $params.DNSLookupNames `
    -DestinationIP $params.DestinationIP `
    -SourceIP $params.SourceIP
Write-Host ""

# 2.5 Latency & Packet Loss
Write-Host "Step 5/8: Latency & Packet Loss Testing" -ForegroundColor Yellow
$intermediateHops = $allResults.Traceroute.Hops | ForEach-Object { $_.IPAddress } | Where-Object { $_ -ne "*" }
$allResults.Latency = Invoke-LatencyDiagnostics `
    -DestinationIP $params.DestinationIP `
    -PingCount $params.PingCount `
    -TimeoutMs $params.PingTimeout `
    -PacketSize $params.PingPacketSize `
    -IntermediateHops $intermediateHops
Write-Host ""

# 2.6 MTU Discovery
Write-Host "Step 6/8: MTU Discovery" -ForegroundColor Yellow
$allResults.MTU = Invoke-MTUDiagnostics `
    -DestinationIP $params.DestinationIP `
    -StartSize $params.MTUTestStart `
    -EndSize $params.MTUTestEnd `
    -StepSize $params.MTUTestStep `
    -TimeoutMs $params.MTUTestTimeout
Write-Host ""

# 2.7 TCP Connectivity
Write-Host "Step 7/8: TCP Connectivity Testing" -ForegroundColor Yellow
$allResults.TCP = Invoke-TCPDiagnostics `
    -DestinationIP $params.DestinationIP `
    -Ports $params.TCPPorts `
    -TimeoutMs $params.TCPTimeout
Write-Host ""

# 2.8 Throughput Testing
Write-Host "Step 8/8: Throughput Testing" -ForegroundColor Yellow
$allResults.Throughput = Invoke-ThroughputTesting `
    -SharePath $params.ThroughputSharePath `
    -LocalTempPath $params.ThroughputLocalTempPath `
    -LargeFileSizesGB $params.LargeFileSizesGB `
    -SmallFileBatches $params.SmallFileBatches
Write-Host ""

$overallEnd = Get-Date
$totalTime = $overallEnd - $overallStart

Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "       All diagnostics complete in $([math]::Round($totalTime.TotalMinutes, 1)) minutes" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host ""

# ============================================================
# Phase 3: Generate Report
# ============================================================

Write-Host "Generating HTML report..." -ForegroundColor Yellow

$reportPath = New-DiagnosticReport `
    -Parameters $params `
    -TracerouteResults $allResults.Traceroute `
    -DNSResults $allResults.DNS `
    -LatencyResults $allResults.Latency `
    -MTUResults $allResults.MTU `
    -TCPResults $allResults.TCP `
    -ThroughputResults $allResults.Throughput `
    -VirtualizationResults $allResults.Virtualization `
    -NICResults $allResults.NIC `
    -RoutingResults $allResults.Routing `
    -OutputPath $params.ReportOutputPath

Write-Host ""
Write-Host "============================================================" -ForegroundColor Green
Write-Host "       REPORT GENERATED SUCCESSFULLY" -ForegroundColor Green
Write-Host "============================================================" -ForegroundColor Green
Write-Host ""
Write-Host "  Report saved to: $reportPath" -ForegroundColor White
Write-Host "  Open in a web browser to view the interactive report." -ForegroundColor Gray
Write-Host "  Use the 'Export to PDF' button for PDF output." -ForegroundColor Gray
Write-Host ""

# Offer to open the report
$openReport = Read-Host "Would you like to open the report now? (Y/N)"
if ($openReport -eq "Y" -or $openReport -eq "y") {
    try {
        Start-Process $reportPath
    }
    catch {
        Write-Host "Could not open the report automatically. Please open it manually." -ForegroundColor Yellow
    }
}

Write-Host ""
Write-Host "Network Diagnostics Tool complete." -ForegroundColor Cyan
