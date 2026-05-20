function New-DiagnosticReport {
    <#
    .SYNOPSIS
        Generates a comprehensive HTML report from all diagnostic results.
        Includes tabbed interface, Chart.js graphs, and PDF-friendly print styles.
    .PARAMETER Parameters
        The user-provided parameters hashtable.
    .PARAMETER TracerouteResults
        Results from network path discovery.
    .PARAMETER DNSResults
        Results from DNS diagnostics.
    .PARAMETER LatencyResults
        Results from latency diagnostics.
    .PARAMETER MTUResults
        Results from MTU discovery.
    .PARAMETER TCPResults
        Results from TCP connectivity testing.
    .PARAMETER ThroughputResults
        Results from throughput testing.
    .PARAMETER VirtualizationResults
        Results from virtualization diagnostics.
    .PARAMETER NICResults
        Results from network interface info.
    .PARAMETER RoutingResults
        Results from routing info.
    .PARAMETER OutputPath
        Path to save the HTML report.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Parameters,

        [Parameter(Mandatory)]
        [hashtable]$TracerouteResults,

        [Parameter(Mandatory)]
        [hashtable]$DNSResults,

        [Parameter(Mandatory)]
        [hashtable]$LatencyResults,

        [Parameter(Mandatory)]
        [hashtable]$MTUResults,

        [Parameter(Mandatory)]
        [hashtable]$TCPResults,

        [Parameter(Mandatory)]
        [hashtable]$ThroughputResults,

        [Parameter(Mandatory)]
        [hashtable]$VirtualizationResults,

        [Parameter()]
        [hashtable]$NICResults = @{},

        [Parameter()]
        [hashtable]$RoutingResults = @{},

        [Parameter(Mandatory)]
        [string]$OutputPath
    )

    Write-Host "[Report] Generating HTML report..." -ForegroundColor Cyan

    $html = Build-HTMLHeader -Parameters $Parameters
    $html += Build-TabNavigation -Parameters $Parameters
    $html += Build-OverviewTab -Parameters $Parameters -TracerouteResults $TracerouteResults -VirtualizationResults $VirtualizationResults
    $html += Build-VirtualizationTab -Parameters $Parameters -VirtualizationResults $VirtualizationResults
    $html += Build-NetworkPathTab -TracerouteResults $TracerouteResults
    $html += Build-DNSTab -DNSResults $DNSResults
    $html += Build-LatencyTab -LatencyResults $LatencyResults
    $html += Build-MTUTab -MTUResults $MTUResults
    $html += Build-TCPTab -TCPResults $TCPResults
    $html += Build-ThroughputTab -ThroughputResults $ThroughputResults
    $html += Build-NICTab -NICResults $NICResults -RoutingResults $RoutingResults
    $html += Build-UserGuideTab
    $html += Build-AboutTab -Parameters $Parameters
    $html += Build-HTMLFooter

    try {
        $outputDir = Split-Path -Path $OutputPath -Parent
        if ($outputDir -and -not (Test-Path $outputDir)) {
            New-Item -Path $outputDir -ItemType Directory -Force | Out-Null
        }
        $html | Out-File -FilePath $OutputPath -Encoding UTF8 -Force
        Write-Host "[Report] Report saved to: $OutputPath" -ForegroundColor Green
    }
    catch {
        Write-Host "[Report] [ERROR] Failed to save report: $_" -ForegroundColor Red
        throw
    }

    return $OutputPath
}

function Build-HTMLHeader {
    param([hashtable]$Parameters)

    $title = if ($Parameters.ReportTitle) { $Parameters.ReportTitle } else { "Network Diagnostics Report" }

    return @"
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>$title</title>
    <script src="https://cdn.jsdelivr.net/npm/chart.js@4.4.0/dist/chart.umd.min.js"></script>
    <style>
        :root {
            --primary: #2563eb;
            --primary-dark: #1d4ed8;
            --success: #16a34a;
            --warning: #d97706;
            --danger: #dc2626;
            --bg: #f8fafc;
            --card-bg: #ffffff;
            --text: #1e293b;
            --text-muted: #64748b;
            --border: #e2e8f0;
        }

        * { margin: 0; padding: 0; box-sizing: border-box; }

        body {
            font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, 'Helvetica Neue', Arial, sans-serif;
            background: var(--bg);
            color: var(--text);
            line-height: 1.6;
        }

        .header {
            background: linear-gradient(135deg, var(--primary) 0%, var(--primary-dark) 100%);
            color: white;
            padding: 24px 32px;
            box-shadow: 0 2px 8px rgba(0,0,0,0.15);
        }

        .header h1 { font-size: 1.5rem; font-weight: 600; }
        .header .subtitle { font-size: 0.875rem; opacity: 0.85; margin-top: 4px; }

        .tab-bar {
            background: white;
            border-bottom: 2px solid var(--border);
            display: flex;
            flex-wrap: wrap;
            padding: 0 16px;
            gap: 0;
            position: sticky;
            top: 0;
            z-index: 100;
            box-shadow: 0 1px 3px rgba(0,0,0,0.08);
        }

        .tab-btn {
            padding: 12px 20px;
            border: none;
            background: none;
            cursor: pointer;
            font-size: 0.85rem;
            font-weight: 500;
            color: var(--text-muted);
            border-bottom: 3px solid transparent;
            transition: all 0.2s;
            white-space: nowrap;
        }

        .tab-btn:hover { color: var(--primary); background: #f1f5f9; }
        .tab-btn.active { color: var(--primary); border-bottom-color: var(--primary); font-weight: 600; }

        .tab-content { display: none; padding: 24px 32px; max-width: 1400px; margin: 0 auto; }
        .tab-content.active { display: block; }

        .card {
            background: var(--card-bg);
            border-radius: 8px;
            border: 1px solid var(--border);
            padding: 20px;
            margin-bottom: 20px;
            box-shadow: 0 1px 3px rgba(0,0,0,0.04);
        }

        .card h3 {
            font-size: 1rem;
            font-weight: 600;
            margin-bottom: 16px;
            padding-bottom: 8px;
            border-bottom: 1px solid var(--border);
            color: var(--primary-dark);
        }

        .card h4 { font-size: 0.9rem; font-weight: 600; margin: 12px 0 8px 0; color: var(--text); }

        table {
            width: 100%;
            border-collapse: collapse;
            font-size: 0.85rem;
        }

        th, td {
            padding: 10px 12px;
            text-align: left;
            border-bottom: 1px solid var(--border);
        }

        th {
            background: #f1f5f9;
            font-weight: 600;
            color: var(--text);
            white-space: nowrap;
        }

        tr:hover { background: #f8fafc; }

        .badge {
            display: inline-block;
            padding: 2px 10px;
            border-radius: 12px;
            font-size: 0.75rem;
            font-weight: 600;
        }

        .badge-success { background: #dcfce7; color: #166534; }
        .badge-warning { background: #fef3c7; color: #92400e; }
        .badge-danger { background: #fee2e2; color: #991b1b; }
        .badge-info { background: #dbeafe; color: #1e40af; }
        .badge-physical { background: #e0e7ff; color: #3730a3; }
        .badge-virtual { background: #fae8ff; color: #86198f; }

        .metric-grid {
            display: grid;
            grid-template-columns: repeat(auto-fit, minmax(200px, 1fr));
            gap: 16px;
            margin-bottom: 20px;
        }

        .metric-card {
            background: #f8fafc;
            border: 1px solid var(--border);
            border-radius: 8px;
            padding: 16px;
            text-align: center;
        }

        .metric-card .value {
            font-size: 1.5rem;
            font-weight: 700;
            color: var(--primary);
        }

        .metric-card .label {
            font-size: 0.75rem;
            color: var(--text-muted);
            margin-top: 4px;
        }

        .chart-container {
            position: relative;
            width: 100%;
            max-width: 800px;
            margin: 16px auto;
        }

        .topology-diagram {
            display: flex;
            align-items: center;
            justify-content: flex-start;
            overflow-x: auto;
            padding: 24px 16px;
            gap: 0;
            min-height: 120px;
        }

        .topo-node {
            display: flex;
            flex-direction: column;
            align-items: center;
            min-width: 120px;
            flex-shrink: 0;
        }

        .topo-icon {
            width: 56px;
            height: 56px;
            border-radius: 12px;
            display: flex;
            align-items: center;
            justify-content: center;
            font-size: 1.4rem;
            font-weight: 700;
            color: white;
            margin-bottom: 8px;
            box-shadow: 0 2px 4px rgba(0,0,0,0.15);
        }

        .topo-icon.source { background: linear-gradient(135deg, #2563eb, #1d4ed8); }
        .topo-icon.destination { background: linear-gradient(135deg, #16a34a, #15803d); }
        .topo-icon.switch { background: linear-gradient(135deg, #7c3aed, #6d28d9); }
        .topo-icon.firewall { background: linear-gradient(135deg, #dc2626, #b91c1c); }
        .topo-icon.router { background: linear-gradient(135deg, #d97706, #b45309); }
        .topo-icon.loadbalancer { background: linear-gradient(135deg, #0891b2, #0e7490); }
        .topo-icon.fabricswitch { background: linear-gradient(135deg, #c026d3, #a21caf); }
        .topo-icon.other { background: linear-gradient(135deg, #475569, #334155); }
        .topo-icon.hypervisor { background: linear-gradient(135deg, #8b5cf6, #7c3aed); }

        .topo-label {
            font-size: 0.7rem;
            font-weight: 600;
            text-align: center;
            max-width: 120px;
            word-wrap: break-word;
        }

        .topo-sublabel {
            font-size: 0.6rem;
            color: var(--text-muted);
            text-align: center;
        }

        .topo-arrow {
            width: 48px;
            height: 2px;
            background: var(--border);
            position: relative;
            flex-shrink: 0;
        }

        .topo-arrow::after {
            content: '';
            position: absolute;
            right: -1px;
            top: -4px;
            border: 5px solid transparent;
            border-left: 7px solid var(--border);
        }

        .recommendation {
            background: #fffbeb;
            border-left: 4px solid var(--warning);
            padding: 12px 16px;
            margin: 8px 0;
            border-radius: 0 4px 4px 0;
            font-size: 0.85rem;
        }

        .guide-section { margin-bottom: 24px; }
        .guide-section h4 { color: var(--primary-dark); margin-bottom: 8px; }
        .guide-section p, .guide-section li { font-size: 0.9rem; line-height: 1.7; }
        .guide-section ul, .guide-section ol { padding-left: 24px; }

        .print-btn {
            position: fixed;
            bottom: 24px;
            right: 24px;
            background: var(--primary);
            color: white;
            border: none;
            padding: 12px 24px;
            border-radius: 8px;
            cursor: pointer;
            font-size: 0.9rem;
            font-weight: 600;
            box-shadow: 0 4px 12px rgba(37,99,235,0.3);
            z-index: 200;
            transition: transform 0.2s;
        }

        .print-btn:hover { transform: translateY(-2px); background: var(--primary-dark); }

        @media print {
            body { background: white; font-size: 10pt; }
            .header { padding: 16px; print-color-adjust: exact; -webkit-print-color-adjust: exact; }
            .tab-bar, .print-btn { display: none !important; }
            .tab-content { display: block !important; padding: 16px 0; page-break-inside: avoid; }
            .tab-content::before {
                content: attr(data-tab-title);
                display: block;
                font-size: 14pt;
                font-weight: 700;
                color: var(--primary-dark);
                margin-bottom: 12px;
                padding-bottom: 6px;
                border-bottom: 2px solid var(--primary);
            }
            .card { box-shadow: none; break-inside: avoid; border: 1px solid #ccc; }
            .chart-container { max-width: 600px; break-inside: avoid; }
            .topology-diagram { flex-wrap: wrap; justify-content: center; }
            table { font-size: 9pt; }
            th { background: #eee !important; print-color-adjust: exact; -webkit-print-color-adjust: exact; }
            .metric-grid { grid-template-columns: repeat(4, 1fr); }
        }
    </style>
</head>
<body>
    <div class="header">
        <h1>$title</h1>
        <div class="subtitle">Generated: $($Parameters.ReportDate) | Author: $($Parameters.ReportAuthor) | Source: $($Parameters.SourceHostname) &rarr; Destination: $($Parameters.DestinationHostname)</div>
    </div>
    <button class="print-btn" onclick="window.print()">Export to PDF</button>
"@
}

function Build-TabNavigation {
    param([hashtable]$Parameters)

    $virtualTab = if ($Parameters.SourceMachineType -eq "Virtual") {
        '<button class="tab-btn" onclick="openTab(event,''virtualization'')">Virtualization</button>'
    } else { '' }

    return @"
    <div class="tab-bar">
        <button class="tab-btn active" onclick="openTab(event,'overview')">Overview</button>
        $virtualTab
        <button class="tab-btn" onclick="openTab(event,'networkpath')">Network Path</button>
        <button class="tab-btn" onclick="openTab(event,'dns')">DNS Analysis</button>
        <button class="tab-btn" onclick="openTab(event,'latency')">Latency &amp; Packet Loss</button>
        <button class="tab-btn" onclick="openTab(event,'mtu')">MTU Analysis</button>
        <button class="tab-btn" onclick="openTab(event,'tcp')">TCP Connectivity</button>
        <button class="tab-btn" onclick="openTab(event,'throughput')">Throughput</button>
        <button class="tab-btn" onclick="openTab(event,'nic')">Network Interface</button>
        <button class="tab-btn" onclick="openTab(event,'userguide')">User Guide</button>
        <button class="tab-btn" onclick="openTab(event,'about')">About</button>
    </div>
"@
}

function Build-OverviewTab {
    param([hashtable]$Parameters, [hashtable]$TracerouteResults, [hashtable]$VirtualizationResults)

    $machineTypeBadge = if ($Parameters.SourceMachineType -eq "Virtual") {
        '<span class="badge badge-virtual">Virtual Machine</span>'
    } else {
        '<span class="badge badge-physical">Physical Machine</span>'
    }

    $destMachineTypeBadge = if ($Parameters.DestinationMachineType -eq "Virtual") {
        '<span class="badge badge-virtual">Virtual</span>'
    } elseif ($Parameters.DestinationMachineType -eq "Physical") {
        '<span class="badge badge-physical">Physical</span>'
    } else {
        '<span class="badge badge-info">Unknown</span>'
    }

    # Build topology diagram
    $topoHtml = '<div class="topology-diagram">'

    # Source node
    $sourceIcon = if ($Parameters.SourceMachineType -eq "Virtual") { "VM" } else { "SRV" }
    $topoHtml += @"
        <div class="topo-node">
            <div class="topo-icon source">$sourceIcon</div>
            <div class="topo-label">$($Parameters.SourceHostname)</div>
            <div class="topo-sublabel">$($Parameters.SourceIP)</div>
            <div class="topo-sublabel">$machineTypeBadge</div>
        </div>
"@

    # If virtual, show hypervisor host
    if ($Parameters.SourceMachineType -eq "Virtual" -and $Parameters.VirtualizationInfo.HostName) {
        $topoHtml += '<div class="topo-arrow"></div>'
        $topoHtml += @"
        <div class="topo-node">
            <div class="topo-icon hypervisor">HV</div>
            <div class="topo-label">$($Parameters.VirtualizationInfo.HostName)</div>
            <div class="topo-sublabel">$($Parameters.VirtualizationInfo.HypervisorType)</div>
            <div class="topo-sublabel">$($Parameters.VirtualizationInfo.vSwitchName)</div>
        </div>
"@
    }

    # Network devices
    foreach ($device in $Parameters.NetworkDevices) {
        $topoHtml += '<div class="topo-arrow"></div>'
        $iconClass = switch -Wildcard ($device.Type.ToLower()) {
            "*switch*"       { if ($device.Type -match "Fabric") { "fabricswitch" } else { "switch" } }
            "*firewall*"     { "firewall" }
            "*router*"       { "router" }
            "*load*"         { "loadbalancer" }
            default          { "other" }
        }
        $iconText = switch -Wildcard ($device.Type.ToLower()) {
            "*switch*"       { if ($device.Type -match "Fabric") { "FS" } else { "SW" } }
            "*firewall*"     { "FW" }
            "*router*"       { "RT" }
            "*load*"         { "LB" }
            default          { "ND" }
        }
        $topoHtml += @"
        <div class="topo-node">
            <div class="topo-icon $iconClass">$iconText</div>
            <div class="topo-label">$($device.Name)</div>
            <div class="topo-sublabel">$($device.InterfaceIP)</div>
            <div class="topo-sublabel">$($device.Type)</div>
        </div>
"@
    }

    # Destination node
    $topoHtml += '<div class="topo-arrow"></div>'
    $destIcon = if ($Parameters.DestinationMachineType -eq "Virtual") { "VM" } else { "DST" }
    $topoHtml += @"
        <div class="topo-node">
            <div class="topo-icon destination">$destIcon</div>
            <div class="topo-label">$($Parameters.DestinationHostname)</div>
            <div class="topo-sublabel">$($Parameters.DestinationIP)</div>
            <div class="topo-sublabel">$destMachineTypeBadge</div>
        </div>
"@
    $topoHtml += '</div>'

    # Device details table
    $deviceTableRows = ""
    foreach ($device in $Parameters.NetworkDevices) {
        $deviceTableRows += @"
        <tr>
            <td>$($device.Order)</td>
            <td><strong>$($device.Name)</strong></td>
            <td>$($device.Type)</td>
            <td>$($device.Make) $($device.Model)</td>
            <td>$($device.FQDN)</td>
            <td>$($device.InterfaceIP)</td>
            <td>$($device.Gateway)</td>
            <td>$($device.SubnetMask)</td>
            <td>$($device.InterfaceSpeed)</td>
            <td>$($device.Notes)</td>
        </tr>
"@
    }

    return @"
    <div id="overview" class="tab-content active" data-tab-title="Overview">
        <div class="card">
            <h3>Network Path Overview</h3>
            $topoHtml
        </div>

        <div class="metric-grid">
            <div class="metric-card">
                <div class="value">$($TracerouteResults.TotalHops)</div>
                <div class="label">Network Hops</div>
            </div>
            <div class="metric-card">
                <div class="value">$($Parameters.NetworkDevices.Count)</div>
                <div class="label">Known Devices</div>
            </div>
            <div class="metric-card">
                <div class="value">$($Parameters.SourceNICSpeed)</div>
                <div class="label">Source NIC Speed</div>
            </div>
            <div class="metric-card">
                <div class="value">$machineTypeBadge</div>
                <div class="label">Source Type</div>
            </div>
        </div>

        <div class="card">
            <h3>Source System</h3>
            <table>
                <tr><th>Property</th><th>Value</th></tr>
                <tr><td>Hostname</td><td>$($Parameters.SourceHostname)</td></tr>
                <tr><td>FQDN</td><td>$($Parameters.SourceFQDN)</td></tr>
                <tr><td>IP Address</td><td>$($Parameters.SourceIP)</td></tr>
                <tr><td>Subnet Mask</td><td>$($Parameters.SourceSubnetMask)</td></tr>
                <tr><td>Default Gateway</td><td>$($Parameters.SourceGateway)</td></tr>
                <tr><td>NIC Name</td><td>$($Parameters.SourceNICName)</td></tr>
                <tr><td>NIC Speed</td><td>$($Parameters.SourceNICSpeed)</td></tr>
                <tr><td>Operating System</td><td>$($Parameters.SourceOS)</td></tr>
                <tr><td>Machine Type</td><td>$machineTypeBadge</td></tr>
            </table>
        </div>

        <div class="card">
            <h3>Destination System</h3>
            <table>
                <tr><th>Property</th><th>Value</th></tr>
                <tr><td>Hostname</td><td>$($Parameters.DestinationHostname)</td></tr>
                <tr><td>FQDN</td><td>$($Parameters.DestinationFQDN)</td></tr>
                <tr><td>IP Address</td><td>$($Parameters.DestinationIP)</td></tr>
                <tr><td>Subnet Mask</td><td>$($Parameters.DestinationSubnetMask)</td></tr>
                <tr><td>Default Gateway</td><td>$($Parameters.DestinationGateway)</td></tr>
                <tr><td>Type</td><td>$($Parameters.DestinationType)</td></tr>
                <tr><td>Machine Type</td><td>$destMachineTypeBadge</td></tr>
            </table>
        </div>

        <div class="card">
            <h3>Network Devices in Path</h3>
            <table>
                <tr>
                    <th>#</th><th>Name</th><th>Type</th><th>Make/Model</th>
                    <th>FQDN</th><th>Interface IP</th><th>Gateway</th>
                    <th>Subnet</th><th>Speed</th><th>Notes</th>
                </tr>
                $deviceTableRows
            </table>
        </div>
    </div>
"@
}

function Build-VirtualizationTab {
    param([hashtable]$Parameters, [hashtable]$VirtualizationResults)

    if ($Parameters.SourceMachineType -ne "Virtual") { return "" }

    $hostInfo = $VirtualizationResults.HypervisorHost
    $vNet = $VirtualizationResults.VirtualNetworking
    $autoDetect = $VirtualizationResults.AutoDetection

    # Recommendations
    $recsHtml = ""
    if ($VirtualizationResults.Recommendations -and $VirtualizationResults.Recommendations.Count -gt 0) {
        foreach ($rec in $VirtualizationResults.Recommendations) {
            $recsHtml += "<div class='recommendation'>$rec</div>"
        }
    }

    # Detected adapters
    $detectedAdapterRows = ""
    if ($vNet.DetectedAdapters) {
        foreach ($adapter in $vNet.DetectedAdapters) {
            $detectedAdapterRows += @"
            <tr>
                <td>$($adapter.Name)</td>
                <td>$($adapter.InterfaceDescription)</td>
                <td><span class="badge badge-info">$($adapter.DetectedVNICType)</span></td>
                <td>$($adapter.LinkSpeed)</td>
                <td>$($adapter.MacAddress)</td>
                <td>$($adapter.MtuSize)</td>
                <td>$($adapter.DriverVersion)</td>
            </tr>
"@
        }
    }

    return @"
    <div id="virtualization" class="tab-content" data-tab-title="Virtualization Analysis">
        <div class="card">
            <h3>Hypervisor Host Details</h3>
            <table>
                <tr><th>Property</th><th>Value</th></tr>
                <tr><td>Hypervisor Type</td><td>$($hostInfo.HypervisorType)</td></tr>
                <tr><td>Hypervisor Version</td><td>$(if ($Parameters.VirtualizationInfo.HypervisorVersion) { $Parameters.VirtualizationInfo.HypervisorVersion } else { 'N/A' })</td></tr>
                <tr><td>Host Name</td><td>$($hostInfo.HostName)</td></tr>
                <tr><td>Host Management IP</td><td>$($hostInfo.HostIP)</td></tr>
                <tr><td>Host FQDN</td><td>$($hostInfo.HostFQDN)</td></tr>
                <tr><td>Cluster</td><td>$($hostInfo.ClusterName)</td></tr>
                <tr><td>Datacenter/Site</td><td>$($hostInfo.DatacenterName)</td></tr>
            </table>
        </div>

        <div class="card">
            <h3>Virtual Network Configuration</h3>
            <table>
                <tr><th>Property</th><th>Value</th></tr>
                <tr><td>Virtual Switch</td><td>$($vNet.vSwitchName)</td></tr>
                <tr><td>vSwitch Type</td><td>$($vNet.vSwitchType)</td></tr>
                <tr><td>Port Group</td><td>$($vNet.PortGroupName)</td></tr>
                <tr><td>VLAN ID</td><td>$($vNet.VLANID)</td></tr>
                <tr><td>vNIC Type</td><td>$($vNet.vNICType)</td></tr>
                <tr><td>vNIC Count</td><td>$($vNet.vNICCount)</td></tr>
                <tr><td>NIC Teaming</td><td>$($vNet.TeamingPolicy)</td></tr>
                <tr><td>SR-IOV</td><td>$($vNet.SRIOVEnabled)</td></tr>
                <tr><td>RSS</td><td>$($vNet.RSSEnabled)</td></tr>
                <tr><td>Physical Uplinks</td><td>$($vNet.PhysicalUplinks)</td></tr>
                <tr><td>Uplink Speed</td><td>$($vNet.UplinkSpeed)</td></tr>
                <tr><td>Traffic Shaping</td><td>$($vNet.TrafficShaping)</td></tr>
                <tr><td>Jumbo Frames</td><td>$($vNet.JumboFrames)</td></tr>
            </table>
        </div>

        <div class="card">
            <h3>Auto-Detected System Information</h3>
            <table>
                <tr><th>Property</th><th>Value</th></tr>
                <tr><td>Detected Hypervisor</td><td>$($autoDetect.DetectedHypervisor)</td></tr>
                <tr><td>Manufacturer</td><td>$($autoDetect.Manufacturer)</td></tr>
                <tr><td>Model</td><td>$($autoDetect.Model)</td></tr>
                <tr><td>BIOS</td><td>$($autoDetect.BIOSManufacturer) $($autoDetect.BIOSVersion)</td></tr>
                <tr><td>Processor</td><td>$($autoDetect.ProcessorName)</td></tr>
                <tr><td>Processor Cores</td><td>$($autoDetect.ProcessorCores)</td></tr>
                <tr><td>Hypervisor Present Flag</td><td>$($autoDetect.HypervisorPresent)</td></tr>
            </table>
        </div>

        $(if ($detectedAdapterRows) { @"
        <div class="card">
            <h3>Detected Virtual Network Adapters</h3>
            <table>
                <tr><th>Name</th><th>Description</th><th>Type</th><th>Speed</th><th>MAC</th><th>MTU</th><th>Driver</th></tr>
                $detectedAdapterRows
            </table>
        </div>
"@ })

        $(if ($recsHtml) { @"
        <div class="card">
            <h3>Recommendations</h3>
            $recsHtml
        </div>
"@ })
    </div>
"@
}

function Build-NetworkPathTab {
    param([hashtable]$TracerouteResults)

    $hopRows = ""
    foreach ($hop in $TracerouteResults.Hops) {
        $statusBadge = switch ($hop.Status) {
            "Success"  { '<span class="badge badge-success">Success</span>' }
            "TimedOut" { '<span class="badge badge-danger">Timed Out</span>' }
            default    { '<span class="badge badge-warning">' + $hop.Status + '</span>' }
        }
        $latency = if ($hop.RoundtripMs -ge 0) { "$($hop.RoundtripMs) ms" } else { "-" }

        $hopRows += @"
        <tr>
            <td>$($hop.HopNumber)</td>
            <td>$($hop.IPAddress)</td>
            <td>$($hop.Hostname)</td>
            <td>$latency</td>
            <td>$statusBadge</td>
        </tr>
"@
    }

    # Build hop latency data for chart
    $hopLabels = ($TracerouteResults.Hops | ForEach-Object { "'Hop $($_.HopNumber)'" }) -join ","
    $hopLatencies = ($TracerouteResults.Hops | ForEach-Object { if ($_.RoundtripMs -ge 0) { $_.RoundtripMs } else { 0 } }) -join ","

    return @"
    <div id="networkpath" class="tab-content" data-tab-title="Network Path (Traceroute)">
        <div class="card">
            <h3>Traceroute Results</h3>
            <p>Destination: <strong>$($TracerouteResults.DestinationIP)</strong> | Max Hops: $($TracerouteResults.MaxHops) | Total Hops: $($TracerouteResults.TotalHops)</p>
            <p>Start: $($TracerouteResults.StartTime) | End: $($TracerouteResults.EndTime)</p>
            <table>
                <tr><th>Hop</th><th>IP Address</th><th>Hostname</th><th>Latency</th><th>Status</th></tr>
                $hopRows
            </table>
        </div>
        <div class="card">
            <h3>Hop Latency Chart</h3>
            <div class="chart-container">
                <canvas id="hopLatencyChart"></canvas>
            </div>
        </div>
    </div>
    <script>
    document.addEventListener('DOMContentLoaded', function() {
        var ctx = document.getElementById('hopLatencyChart');
        if (ctx) {
            new Chart(ctx, {
                type: 'bar',
                data: {
                    labels: [$hopLabels],
                    datasets: [{
                        label: 'Latency (ms)',
                        data: [$hopLatencies],
                        backgroundColor: 'rgba(37, 99, 235, 0.6)',
                        borderColor: 'rgba(37, 99, 235, 1)',
                        borderWidth: 1
                    }]
                },
                options: {
                    responsive: true,
                    plugins: { legend: { display: false } },
                    scales: { y: { beginAtZero: true, title: { display: true, text: 'Latency (ms)' } } }
                }
            });
        }
    });
    </script>
"@
}

function Build-DNSTab {
    param([hashtable]$DNSResults)

    # Server comparison table
    $serverRows = ""
    foreach ($srv in $DNSResults.ServerResults) {
        $reachBadge = if ($srv.Reachable) { '<span class="badge badge-success">Yes</span>' } else { '<span class="badge badge-danger">No</span>' }
        $serverRows += @"
        <tr>
            <td>$($srv.ServerName)</td>
            <td>$($srv.ServerIP)</td>
            <td>$reachBadge</td>
            <td>$(if ($srv.AverageMs -ge 0) { "$($srv.AverageMs) ms" } else { "N/A" })</td>
            <td>$($srv.Lookups.Count)</td>
            <td>$(($srv.Lookups | Where-Object { $_.Success }).Count)</td>
        </tr>
"@
    }

    # Forward lookup table
    $forwardRows = ""
    foreach ($lookup in $DNSResults.ForwardLookups) {
        $statusBadge = if ($lookup.Success) { '<span class="badge badge-success">OK</span>' } else { '<span class="badge badge-danger">Failed</span>' }
        $forwardRows += @"
        <tr>
            <td>$($lookup.QueryName)</td>
            <td>$($lookup.ServerName) ($($lookup.ServerIP))</td>
            <td>$(($lookup.Result -join ', '))</td>
            <td>$(if ($lookup.ResponseMs -ge 0) { "$($lookup.ResponseMs) ms" } else { "N/A" })</td>
            <td>$statusBadge</td>
            <td>$(if ($lookup.Error) { $lookup.Error } else { "" })</td>
        </tr>
"@
    }

    # Reverse lookup table
    $reverseRows = ""
    foreach ($rev in $DNSResults.ReverseLookups) {
        $statusBadge = if ($rev.Success) { '<span class="badge badge-success">OK</span>' } else { '<span class="badge badge-warning">Failed</span>' }
        $reverseRows += @"
        <tr>
            <td>$($rev.IPAddress)</td>
            <td>$($rev.ServerName)</td>
            <td>$(if ($rev.Hostname) { $rev.Hostname } else { "N/A" })</td>
            <td>$(if ($rev.ResponseMs -ge 0) { "$($rev.ResponseMs) ms" } else { "N/A" })</td>
            <td>$statusBadge</td>
        </tr>
"@
    }

    # DNS response time chart data
    $dnsServerLabels = ($DNSResults.ServerResults | ForEach-Object { "'$($_.ServerName)'" }) -join ","
    $dnsAvgMs = ($DNSResults.ServerResults | ForEach-Object { if ($_.AverageMs -ge 0) { $_.AverageMs } else { 0 } }) -join ","

    return @"
    <div id="dns" class="tab-content" data-tab-title="DNS Analysis">
        <div class="metric-grid">
            <div class="metric-card">
                <div class="value">$($DNSResults.Summary.TotalForwardLookups)</div>
                <div class="label">Forward Lookups</div>
            </div>
            <div class="metric-card">
                <div class="value">$($DNSResults.Summary.SuccessfulForward)</div>
                <div class="label">Successful</div>
            </div>
            <div class="metric-card">
                <div class="value" style="color: $(if ($DNSResults.Summary.FailedForward -gt 0) { 'var(--danger)' } else { 'var(--success)' })">$($DNSResults.Summary.FailedForward)</div>
                <div class="label">Failed</div>
            </div>
            <div class="metric-card">
                <div class="value">$($DNSResults.Summary.FastestServer)</div>
                <div class="label">Fastest Server</div>
            </div>
        </div>

        <div class="card">
            <h3>DNS Server Comparison</h3>
            <table>
                <tr><th>Server</th><th>IP</th><th>Reachable</th><th>Avg Response</th><th>Queries</th><th>Successful</th></tr>
                $serverRows
            </table>
        </div>

        <div class="card">
            <h3>DNS Server Response Times</h3>
            <div class="chart-container">
                <canvas id="dnsResponseChart"></canvas>
            </div>
        </div>

        <div class="card">
            <h3>Forward Lookups</h3>
            <table>
                <tr><th>Query</th><th>Server</th><th>Result</th><th>Response Time</th><th>Status</th><th>Error</th></tr>
                $forwardRows
            </table>
        </div>

        <div class="card">
            <h3>Reverse Lookups</h3>
            <table>
                <tr><th>IP Address</th><th>Server</th><th>Hostname</th><th>Response Time</th><th>Status</th></tr>
                $reverseRows
            </table>
        </div>
    </div>
    <script>
    document.addEventListener('DOMContentLoaded', function() {
        var ctx = document.getElementById('dnsResponseChart');
        if (ctx) {
            new Chart(ctx, {
                type: 'bar',
                data: {
                    labels: [$dnsServerLabels],
                    datasets: [{
                        label: 'Average Response (ms)',
                        data: [$dnsAvgMs],
                        backgroundColor: 'rgba(22, 163, 74, 0.6)',
                        borderColor: 'rgba(22, 163, 74, 1)',
                        borderWidth: 1
                    }]
                },
                options: {
                    responsive: true,
                    plugins: { legend: { display: false } },
                    scales: { y: { beginAtZero: true, title: { display: true, text: 'Response Time (ms)' } } }
                }
            });
        }
    });
    </script>
"@
}

function Build-LatencyTab {
    param([hashtable]$LatencyResults)

    $dest = $LatencyResults.DestinationTest

    $lossColor = if ($dest.PacketLossPercent -eq 0) { "var(--success)" }
                 elseif ($dest.PacketLossPercent -lt 5) { "var(--warning)" }
                 else { "var(--danger)" }

    # Hop latency comparison
    $hopTestRows = ""
    foreach ($hop in $LatencyResults.HopTests) {
        $lossBadge = if ($hop.PacketLossPercent -eq 0) { '<span class="badge badge-success">0%</span>' }
                     elseif ($hop.PacketLossPercent -lt 5) { '<span class="badge badge-warning">' + $hop.PacketLossPercent + '%</span>' }
                     else { '<span class="badge badge-danger">' + $hop.PacketLossPercent + '%</span>' }
        $hopTestRows += @"
        <tr>
            <td>$($hop.Target)</td>
            <td>$($hop.AvgMs) ms</td>
            <td>$($hop.MinMs) ms</td>
            <td>$($hop.MaxMs) ms</td>
            <td>$($hop.JitterMs) ms</td>
            <td>$lossBadge</td>
            <td>$($hop.Sent)</td>
        </tr>
"@
    }

    # Latency distribution chart data for destination
    $latencyData = ($dest.AllLatencies | Where-Object { $_ -ge 0 }) -join ","
    $latencyLabels = (1..($dest.AllLatencies | Where-Object { $_ -ge 0 }).Count | ForEach-Object { $_ }) -join ","

    return @"
    <div id="latency" class="tab-content" data-tab-title="Latency &amp; Packet Loss">
        <div class="metric-grid">
            <div class="metric-card">
                <div class="value">$($dest.AvgMs) ms</div>
                <div class="label">Average Latency</div>
            </div>
            <div class="metric-card">
                <div class="value">$($dest.MinMs) ms</div>
                <div class="label">Minimum</div>
            </div>
            <div class="metric-card">
                <div class="value">$($dest.MaxMs) ms</div>
                <div class="label">Maximum</div>
            </div>
            <div class="metric-card">
                <div class="value">$($dest.JitterMs) ms</div>
                <div class="label">Jitter</div>
            </div>
            <div class="metric-card">
                <div class="value">$($dest.StdDevMs) ms</div>
                <div class="label">Std Deviation</div>
            </div>
            <div class="metric-card">
                <div class="value" style="color: $lossColor">$($dest.PacketLossPercent)%</div>
                <div class="label">Packet Loss</div>
            </div>
            <div class="metric-card">
                <div class="value">$($dest.Sent)</div>
                <div class="label">Packets Sent</div>
            </div>
            <div class="metric-card">
                <div class="value">$($dest.Received)</div>
                <div class="label">Packets Received</div>
            </div>
        </div>

        <div class="card">
            <h3>Destination Ping Results - $($dest.Target)</h3>
            <table>
                <tr><th>Metric</th><th>Value</th></tr>
                <tr><td>Target</td><td>$($dest.Target)</td></tr>
                <tr><td>Packet Size</td><td>$($dest.PacketSize) bytes</td></tr>
                <tr><td>Timeout</td><td>$($dest.TimeoutMs) ms</td></tr>
                <tr><td>Sent / Received / Lost</td><td>$($dest.Sent) / $($dest.Received) / $($dest.Lost)</td></tr>
                <tr><td>Min / Avg / Max</td><td>$($dest.MinMs) / $($dest.AvgMs) / $($dest.MaxMs) ms</td></tr>
                <tr><td>Jitter</td><td>$($dest.JitterMs) ms</td></tr>
                <tr><td>Standard Deviation</td><td>$($dest.StdDevMs) ms</td></tr>
            </table>
        </div>

        <div class="card">
            <h3>Latency Over Time (Destination)</h3>
            <div class="chart-container">
                <canvas id="latencyTimeChart"></canvas>
            </div>
        </div>

        $(if ($hopTestRows) { @"
        <div class="card">
            <h3>Per-Hop Latency Comparison</h3>
            <table>
                <tr><th>Hop IP</th><th>Avg</th><th>Min</th><th>Max</th><th>Jitter</th><th>Loss</th><th>Count</th></tr>
                $hopTestRows
            </table>
        </div>
"@ })
    </div>
    <script>
    document.addEventListener('DOMContentLoaded', function() {
        var ctx = document.getElementById('latencyTimeChart');
        if (ctx) {
            var data = [$latencyData];
            new Chart(ctx, {
                type: 'line',
                data: {
                    labels: data.map(function(_, i) { return i + 1; }),
                    datasets: [{
                        label: 'Latency (ms)',
                        data: data,
                        borderColor: 'rgba(37, 99, 235, 1)',
                        backgroundColor: 'rgba(37, 99, 235, 0.1)',
                        fill: true,
                        tension: 0.3,
                        pointRadius: data.length > 100 ? 0 : 2,
                        borderWidth: 1.5
                    }]
                },
                options: {
                    responsive: true,
                    plugins: { legend: { display: false } },
                    scales: {
                        x: { title: { display: true, text: 'Ping #' } },
                        y: { beginAtZero: true, title: { display: true, text: 'Latency (ms)' } }
                    }
                }
            });
        }
    });
    </script>
"@
}

function Build-MTUTab {
    param([hashtable]$MTUResults)

    $testRows = ""
    foreach ($test in $MTUResults.TestResults) {
        $statusBadge = if ($test.Success) { '<span class="badge badge-success">Pass</span>' } else { '<span class="badge badge-danger">Blocked</span>' }
        $testRows += @"
        <tr>
            <td>$($test.MTUSize)</td>
            <td>$($test.PayloadSize)</td>
            <td>$statusBadge</td>
            <td>$(if ($test.ResponseMs -ge 0) { "$($test.ResponseMs) ms" } else { "-" })</td>
        </tr>
"@
    }

    $mtuColor = if ($MTUResults.PathMTU -ge 1500) { "var(--success)" }
                elseif ($MTUResults.PathMTU -ge 1400) { "var(--warning)" }
                elseif ($MTUResults.PathMTU -gt 0) { "var(--danger)" }
                else { "var(--text-muted)" }

    # MTU chart data
    $mtuLabels = ($MTUResults.TestResults | ForEach-Object { $_.MTUSize }) -join ","
    $mtuSuccess = ($MTUResults.TestResults | ForEach-Object { if ($_.Success) { 1 } else { 0 } }) -join ","

    return @"
    <div id="mtu" class="tab-content" data-tab-title="MTU Analysis">
        <div class="metric-grid">
            <div class="metric-card">
                <div class="value" style="color: $mtuColor">$(if ($MTUResults.PathMTU -gt 0) { "$($MTUResults.PathMTU) B" } else { "N/A" })</div>
                <div class="label">Path MTU</div>
            </div>
            <div class="metric-card">
                <div class="value">$($MTUResults.StartSize) B</div>
                <div class="label">Test Start</div>
            </div>
            <div class="metric-card">
                <div class="value">$($MTUResults.EndSize) B</div>
                <div class="label">Test End</div>
            </div>
            <div class="metric-card">
                <div class="value">$($MTUResults.TestResults.Count)</div>
                <div class="label">Tests Run</div>
            </div>
        </div>

        <div class="card">
            <h3>MTU Discovery Results</h3>
            <div class="chart-container">
                <canvas id="mtuChart"></canvas>
            </div>
        </div>

        <div class="card">
            <h3>MTU Test Details</h3>
            <table>
                <tr><th>MTU Size (bytes)</th><th>Payload Size</th><th>Status</th><th>Response Time</th></tr>
                $testRows
            </table>
        </div>
    </div>
    <script>
    document.addEventListener('DOMContentLoaded', function() {
        var ctx = document.getElementById('mtuChart');
        if (ctx) {
            new Chart(ctx, {
                type: 'bar',
                data: {
                    labels: [$mtuLabels],
                    datasets: [{
                        label: 'MTU Test Result',
                        data: [$mtuSuccess],
                        backgroundColor: [$mtuSuccess].map(function(v) { return v ? 'rgba(22,163,74,0.6)' : 'rgba(220,38,38,0.6)'; }),
                        borderColor: [$mtuSuccess].map(function(v) { return v ? 'rgba(22,163,74,1)' : 'rgba(220,38,38,1)'; }),
                        borderWidth: 1
                    }]
                },
                options: {
                    responsive: true,
                    plugins: { legend: { display: false } },
                    scales: {
                        x: { title: { display: true, text: 'MTU Size (bytes)' } },
                        y: { display: false, max: 1.5 }
                    }
                }
            });
        }
    });
    </script>
"@
}

function Build-TCPTab {
    param([hashtable]$TCPResults)

    $portRows = ""
    foreach ($port in $TCPResults.PortResults) {
        $statusBadge = if ($port.IsOpen) { '<span class="badge badge-success">Open</span>' } else { '<span class="badge badge-danger">Closed/Filtered</span>' }
        $tlsInfo = ""
        if ($port.TLSInfo -and -not $port.TLSInfo.Error) {
            $tlsInfo = "$($port.TLSInfo.Protocol) | $($port.TLSInfo.CipherAlgorithm)/$($port.TLSInfo.CipherStrength)bit | Handshake: $($port.TLSInfo.HandshakeMs)ms"
        }
        elseif ($port.TLSInfo -and $port.TLSInfo.Error) {
            $tlsInfo = "TLS Error: $($port.TLSInfo.Error)"
        }

        $portRows += @"
        <tr>
            <td><strong>$($port.Port)</strong></td>
            <td>$($port.ServiceName)</td>
            <td>$statusBadge</td>
            <td>$(if ($port.ConnectionMs -ge 0) { "$($port.ConnectionMs) ms" } else { "-" })</td>
            <td style="font-size:0.75rem">$tlsInfo</td>
            <td style="font-size:0.75rem">$(if ($port.BannerGrab) { [System.Web.HttpUtility]::HtmlEncode($port.BannerGrab) } else { "" })</td>
            <td style="font-size:0.75rem;color:var(--danger)">$(if ($port.Error -and -not $port.IsOpen) { $port.Error } else { "" })</td>
        </tr>
"@
    }

    # TCP chart
    $tcpLabels = ($TCPResults.PortResults | ForEach-Object { "'$($_.Port) ($($_.ServiceName))'" }) -join ","
    $tcpConnMs = ($TCPResults.PortResults | ForEach-Object { if ($_.ConnectionMs -ge 0) { $_.ConnectionMs } else { 0 } }) -join ","
    $tcpColors = ($TCPResults.PortResults | ForEach-Object { if ($_.IsOpen) { "'rgba(22,163,74,0.6)'" } else { "'rgba(220,38,38,0.6)'" } }) -join ","

    return @"
    <div id="tcp" class="tab-content" data-tab-title="TCP Connectivity">
        <div class="metric-grid">
            <div class="metric-card">
                <div class="value">$($TCPResults.Summary.TotalPorts)</div>
                <div class="label">Ports Tested</div>
            </div>
            <div class="metric-card">
                <div class="value" style="color:var(--success)">$($TCPResults.Summary.OpenPorts)</div>
                <div class="label">Open</div>
            </div>
            <div class="metric-card">
                <div class="value" style="color:var(--danger)">$($TCPResults.Summary.ClosedPorts)</div>
                <div class="label">Closed/Filtered</div>
            </div>
            <div class="metric-card">
                <div class="value">$(if ($TCPResults.Summary.AvgConnectionMs -ge 0) { "$($TCPResults.Summary.AvgConnectionMs) ms" } else { "N/A" })</div>
                <div class="label">Avg Connect Time</div>
            </div>
        </div>

        <div class="card">
            <h3>TCP Connection Times</h3>
            <div class="chart-container">
                <canvas id="tcpChart"></canvas>
            </div>
        </div>

        <div class="card">
            <h3>Port Test Results - $($TCPResults.DestinationIP)</h3>
            <table>
                <tr><th>Port</th><th>Service</th><th>Status</th><th>Connect Time</th><th>TLS Details</th><th>Banner</th><th>Error</th></tr>
                $portRows
            </table>
        </div>
    </div>
    <script>
    document.addEventListener('DOMContentLoaded', function() {
        var ctx = document.getElementById('tcpChart');
        if (ctx) {
            new Chart(ctx, {
                type: 'bar',
                data: {
                    labels: [$tcpLabels],
                    datasets: [{
                        label: 'Connection Time (ms)',
                        data: [$tcpConnMs],
                        backgroundColor: [$tcpColors],
                        borderWidth: 1
                    }]
                },
                options: {
                    responsive: true,
                    plugins: { legend: { display: false } },
                    scales: { y: { beginAtZero: true, title: { display: true, text: 'Connection Time (ms)' } } }
                }
            });
        }
    });
    </script>
"@
}

function Build-ThroughputTab {
    param([hashtable]$ThroughputResults)

    # Large file results table
    $largeRows = ""
    foreach ($result in $ThroughputResults.LargeFileResults) {
        $errorNote = if ($result.Error) { '<br><span style="color:var(--danger);font-size:0.75rem">' + $result.Error + '</span>' } else { "" }
        $largeRows += @"
        <tr>
            <td>${($result.FileSizeGB)} GB</td>
            <td>$($result.FileType)</td>
            <td>$(if ($result.WriteSpeedMBps -ge 0) { "$($result.WriteSpeedMBps) MB/s" } else { "N/A" })</td>
            <td>$(if ($result.ReadSpeedMBps -ge 0) { "$($result.ReadSpeedMBps) MB/s" } else { "N/A" })</td>
            <td>$(if ($result.WriteThroughputGbps -ge 0) { "$($result.WriteThroughputGbps) Gbps" } else { "N/A" })</td>
            <td>$(if ($result.ReadThroughputGbps -ge 0) { "$($result.ReadThroughputGbps) Gbps" } else { "N/A" })</td>
            <td>$(if ($result.WriteTimeSeconds -ge 0) { "$($result.WriteTimeSeconds)s" } else { "N/A" }) / $(if ($result.ReadTimeSeconds -ge 0) { "$($result.ReadTimeSeconds)s" } else { "N/A" })$errorNote</td>
        </tr>
"@
    }

    # Small file results table
    $smallRows = ""
    foreach ($result in $ThroughputResults.SmallFileResults) {
        $errorNote = if ($result.Error) { '<br><span style="color:var(--danger);font-size:0.75rem">' + $result.Error + '</span>' } else { "" }
        $totalMB = [math]::Round($result.TotalSizeBytes / 1048576, 2)
        $smallRows += @"
        <tr>
            <td>$($result.FileCount)</td>
            <td>$($result.MinSizeKB) - $($result.MaxSizeKB) KB</td>
            <td>$($result.AvgFileSizeKB) KB</td>
            <td>$totalMB MB</td>
            <td>$(if ($result.WriteSpeedMBps -ge 0) { "$($result.WriteSpeedMBps) MB/s" } else { "N/A" })</td>
            <td>$(if ($result.ReadSpeedMBps -ge 0) { "$($result.ReadSpeedMBps) MB/s" } else { "N/A" })</td>
            <td>$(if ($result.WriteIOPS -ge 0) { "$($result.WriteIOPS)" } else { "N/A" })</td>
            <td>$(if ($result.ReadIOPS -ge 0) { "$($result.ReadIOPS)" } else { "N/A" })</td>
            <td>$(if ($result.WriteTimeSeconds -ge 0) { "$($result.WriteTimeSeconds)s" } else { "N/A" }) / $(if ($result.ReadTimeSeconds -ge 0) { "$($result.ReadTimeSeconds)s" } else { "N/A" })$errorNote</td>
        </tr>
"@
    }

    # Throughput chart data
    $largeLabels = ($ThroughputResults.LargeFileResults | ForEach-Object { "'$($_.FileSizeGB) GB'" }) -join ","
    $largeWrite = ($ThroughputResults.LargeFileResults | ForEach-Object { if ($_.WriteSpeedMBps -ge 0) { $_.WriteSpeedMBps } else { 0 } }) -join ","
    $largeRead = ($ThroughputResults.LargeFileResults | ForEach-Object { if ($_.ReadSpeedMBps -ge 0) { $_.ReadSpeedMBps } else { 0 } }) -join ","

    $smallLabels = ($ThroughputResults.SmallFileResults | ForEach-Object { "'$($_.FileCount) files'" }) -join ","
    $smallWriteIOPS = ($ThroughputResults.SmallFileResults | ForEach-Object { if ($_.WriteIOPS -ge 0) { $_.WriteIOPS } else { 0 } }) -join ","
    $smallReadIOPS = ($ThroughputResults.SmallFileResults | ForEach-Object { if ($_.ReadIOPS -ge 0) { $_.ReadIOPS } else { 0 } }) -join ","

    $shareStatus = if ($ThroughputResults.ShareAccessible) { '<span class="badge badge-success">Accessible</span>' } else { '<span class="badge badge-danger">Not Accessible</span>' }

    return @"
    <div id="throughput" class="tab-content" data-tab-title="Throughput Testing">
        <div class="card">
            <h3>Test Configuration</h3>
            <table>
                <tr><th>Property</th><th>Value</th></tr>
                <tr><td>Network Share</td><td>$($ThroughputResults.SharePath) $shareStatus</td></tr>
                <tr><td>Local Temp Path</td><td>$($ThroughputResults.LocalTempPath)</td></tr>
                <tr><td>Start Time</td><td>$($ThroughputResults.StartTime)</td></tr>
                <tr><td>End Time</td><td>$($ThroughputResults.EndTime)</td></tr>
            </table>
        </div>

        <div class="card">
            <h3>Single Large File Transfer (Zeroed Files)</h3>
            <table>
                <tr><th>Size</th><th>Type</th><th>Write Speed</th><th>Read Speed</th><th>Write Throughput</th><th>Read Throughput</th><th>Time (Write/Read)</th></tr>
                $largeRows
            </table>
        </div>

        <div class="card">
            <h3>Large File Throughput Comparison</h3>
            <div class="chart-container">
                <canvas id="throughputLargeChart"></canvas>
            </div>
        </div>

        <div class="card">
            <h3>Multiple Small File Transfer (Random Data)</h3>
            <table>
                <tr><th>File Count</th><th>Size Range</th><th>Avg Size</th><th>Total Size</th><th>Write Speed</th><th>Read Speed</th><th>Write IOPS</th><th>Read IOPS</th><th>Time (W/R)</th></tr>
                $smallRows
            </table>
        </div>

        <div class="card">
            <h3>Small File IOPS Comparison</h3>
            <div class="chart-container">
                <canvas id="throughputSmallChart"></canvas>
            </div>
        </div>
    </div>
    <script>
    document.addEventListener('DOMContentLoaded', function() {
        var ctx1 = document.getElementById('throughputLargeChart');
        if (ctx1) {
            new Chart(ctx1, {
                type: 'bar',
                data: {
                    labels: [$largeLabels],
                    datasets: [
                        { label: 'Write (MB/s)', data: [$largeWrite], backgroundColor: 'rgba(37,99,235,0.6)', borderColor: 'rgba(37,99,235,1)', borderWidth: 1 },
                        { label: 'Read (MB/s)', data: [$largeRead], backgroundColor: 'rgba(22,163,74,0.6)', borderColor: 'rgba(22,163,74,1)', borderWidth: 1 }
                    ]
                },
                options: {
                    responsive: true,
                    scales: { y: { beginAtZero: true, title: { display: true, text: 'Speed (MB/s)' } } }
                }
            });
        }

        var ctx2 = document.getElementById('throughputSmallChart');
        if (ctx2) {
            new Chart(ctx2, {
                type: 'bar',
                data: {
                    labels: [$smallLabels],
                    datasets: [
                        { label: 'Write IOPS', data: [$smallWriteIOPS], backgroundColor: 'rgba(124,58,237,0.6)', borderColor: 'rgba(124,58,237,1)', borderWidth: 1 },
                        { label: 'Read IOPS', data: [$smallReadIOPS], backgroundColor: 'rgba(217,119,6,0.6)', borderColor: 'rgba(217,119,6,1)', borderWidth: 1 }
                    ]
                },
                options: {
                    responsive: true,
                    scales: { y: { beginAtZero: true, title: { display: true, text: 'IOPS' } } }
                }
            });
        }
    });
    </script>
"@
}

function Build-NICTab {
    param([hashtable]$NICResults, [hashtable]$RoutingResults)

    $nicDetails = ""
    if ($NICResults.Details -and $NICResults.Details.Count -gt 0) {
        $rows = ""
        foreach ($key in $NICResults.Details.Keys) {
            $rows += "<tr><td>$key</td><td>$($NICResults.Details[$key])</td></tr>"
        }
        $nicDetails = @"
        <div class="card">
            <h3>Network Interface Details - $($NICResults.InterfaceName)</h3>
            <table>
                <tr><th>Property</th><th>Value</th></tr>
                $rows
            </table>
        </div>
"@
    }

    $nicStats = ""
    if ($NICResults.Statistics -and $NICResults.Statistics.Count -gt 0) {
        $rows = ""
        foreach ($key in $NICResults.Statistics.Keys) {
            $val = $NICResults.Statistics[$key]
            $displayVal = if ($key -match "Bytes" -and $val -gt 0) {
                "$val ($([math]::Round($val / 1073741824, 2)) GB)"
            } else { $val }
            $rows += "<tr><td>$key</td><td>$displayVal</td></tr>"
        }
        $nicStats = @"
        <div class="card">
            <h3>Interface Statistics</h3>
            <table>
                <tr><th>Metric</th><th>Value</th></tr>
                $rows
            </table>
        </div>
"@
    }

    $routeInfo = ""
    if ($RoutingResults.BestRoute) {
        $routeRows = ""
        foreach ($key in $RoutingResults.BestRoute.Keys) {
            $routeRows += "<tr><td>$key</td><td>$($RoutingResults.BestRoute[$key])</td></tr>"
        }
        $routeInfo = @"
        <div class="card">
            <h3>Best Route to $($RoutingResults.DestinationIP)</h3>
            <table>
                <tr><th>Property</th><th>Value</th></tr>
                $routeRows
            </table>
        </div>
"@
    }

    $routeTable = ""
    if ($RoutingResults.Routes -and $RoutingResults.Routes.Count -gt 0) {
        $rows = ""
        foreach ($route in $RoutingResults.Routes) {
            $rows += "<tr><td>$($route.DestinationPrefix)</td><td>$($route.NextHop)</td><td>$($route.InterfaceAlias)</td><td>$($route.RouteMetric)</td></tr>"
        }
        $routeTable = @"
        <div class="card">
            <h3>Routing Table (Selected Entries)</h3>
            <table>
                <tr><th>Destination</th><th>Next Hop</th><th>Interface</th><th>Metric</th></tr>
                $rows
            </table>
        </div>
"@
    }

    return @"
    <div id="nic" class="tab-content" data-tab-title="Network Interface &amp; Routing">
        $nicDetails
        $nicStats
        $routeInfo
        $routeTable
    </div>
"@
}

function Build-UserGuideTab {
    return @"
    <div id="userguide" class="tab-content" data-tab-title="User Guide">
        <div class="card">
            <h3>Network Diagnostics Tool - User Guide</h3>

            <div class="guide-section">
                <h4>1. Overview</h4>
                <p>This tool performs comprehensive network diagnostics between a source and destination system, testing all potential network components and bottlenecks. It generates this interactive HTML report with detailed results, graphs, and analysis.</p>
            </div>

            <div class="guide-section">
                <h4>2. Prerequisites</h4>
                <ul>
                    <li>Windows PowerShell 5.1 or PowerShell 7+ installed on the source system</li>
                    <li>Administrative privileges on the source system (for NIC statistics, routing info)</li>
                    <li>Network access to the destination system</li>
                    <li>For throughput testing: a writable network share accessible from the source</li>
                    <li>Sufficient disk space for test file generation (up to the largest file size configured)</li>
                </ul>
            </div>

            <div class="guide-section">
                <h4>3. Running the Tool</h4>
                <ol>
                    <li>Open PowerShell as Administrator on the source system</li>
                    <li>Navigate to the NetworkDiagnostics directory</li>
                    <li>Run: <code>.\Invoke-NetworkDiagnostics.ps1</code></li>
                    <li>The tool will interactively prompt for all required values - no defaults are assumed</li>
                    <li>Provide accurate values for each prompt to ensure reliable results</li>
                    <li>Wait for all tests to complete (duration depends on configuration)</li>
                    <li>The HTML report will be generated at the specified output path</li>
                </ol>
            </div>

            <div class="guide-section">
                <h4>4. Understanding the Tabs</h4>
                <ul>
                    <li><strong>Overview</strong> - Network topology diagram showing all devices in the path, source/destination details, and summary metrics</li>
                    <li><strong>Virtualization</strong> - (Virtual machines only) Hypervisor host details, virtual switch configuration, vNIC type, SR-IOV/RSS status, and optimization recommendations</li>
                    <li><strong>Network Path</strong> - Traceroute results showing every hop with latency, plus a hop latency chart</li>
                    <li><strong>DNS Analysis</strong> - Forward and reverse DNS lookup results across all configured DNS servers with response time comparison</li>
                    <li><strong>Latency &amp; Packet Loss</strong> - ICMP ping statistics including min/max/avg latency, jitter, standard deviation, and packet loss percentage with time-series chart</li>
                    <li><strong>MTU Analysis</strong> - Path MTU discovery results showing the maximum packet size that can traverse the path without fragmentation</li>
                    <li><strong>TCP Connectivity</strong> - Port reachability testing with connection timing, TLS handshake details, and banner grabbing</li>
                    <li><strong>Throughput</strong> - File transfer performance including large zeroed file and small random file batch tests with speed (MB/s), throughput (Gbps), and IOPS metrics</li>
                    <li><strong>Network Interface</strong> - Source NIC details (speed, duplex, driver, MTU, errors) and routing table information</li>
                </ul>
            </div>

            <div class="guide-section">
                <h4>5. Physical vs Virtual Machine Considerations</h4>
                <p>When the source is a virtual machine, additional diagnostics are performed:</p>
                <ul>
                    <li><strong>Hypervisor detection</strong> - Auto-detects VMware, Hyper-V, KVM, Xen, Nutanix, and cloud platforms</li>
                    <li><strong>vNIC type analysis</strong> - Identifies the virtual NIC driver (VMXNet3, E1000E, VirtIO, etc.) which significantly impacts performance</li>
                    <li><strong>SR-IOV status</strong> - Checks if Single Root I/O Virtualization is enabled for near-native network performance</li>
                    <li><strong>RSS/VMQ status</strong> - Verifies Receive Side Scaling and Virtual Machine Queue configuration</li>
                    <li><strong>vSwitch configuration</strong> - Documents the virtual switch type, port group, VLAN, and teaming policies</li>
                    <li><strong>Recommendations</strong> - Provides actionable suggestions to optimize virtual network performance</li>
                </ul>
            </div>

            <div class="guide-section">
                <h4>6. Throughput Testing Details</h4>
                <p><strong>Single Large File Tests:</strong> Creates zeroed files of specified sizes (e.g. 1GB, 2GB, 4GB) and copies them to/from the network share. Measures sequential read/write throughput in MB/s and Gbps.</p>
                <p><strong>Multiple Small File Tests:</strong> Generates batches of random-data files (e.g. 10,000 or 100,000 files of 1KB-1MB) and copies them to/from the network share. Measures both throughput (MB/s) and IOPS. This test reveals the impact of filesystem metadata operations and small packet overhead.</p>
            </div>

            <div class="guide-section">
                <h4>7. Exporting to PDF</h4>
                <p>Click the <strong>"Export to PDF"</strong> button in the bottom-right corner. This triggers the browser's Print dialog. Select "Save as PDF" as the destination. The report automatically reformats for print:</p>
                <ul>
                    <li>All tabs are expanded and shown sequentially</li>
                    <li>Tab navigation bar is hidden</li>
                    <li>Each section gets a clear heading</li>
                    <li>Charts and tables are optimized for print layout</li>
                    <li>Page breaks are handled automatically</li>
                </ul>
            </div>

            <div class="guide-section">
                <h4>8. Interpreting Results</h4>
                <ul>
                    <li><strong>Packet Loss &gt; 1%</strong> - Indicates a potential network issue requiring investigation</li>
                    <li><strong>Jitter &gt; 5ms</strong> - May impact real-time applications (VoIP, video)</li>
                    <li><strong>MTU &lt; 1500</strong> - Suggests a device in the path is reducing maximum packet size (possibly a VPN or tunnel)</li>
                    <li><strong>TCP Connection &gt; 100ms</strong> - May indicate network congestion or distant endpoints</li>
                    <li><strong>Throughput &lt; 50% of NIC speed</strong> - Suggests a bottleneck in the network path, storage, or configuration</li>
                    <li><strong>Low IOPS with small files</strong> - Common with high-latency paths; consider batching or compression strategies</li>
                </ul>
            </div>

            <div class="guide-section">
                <h4>9. Troubleshooting Common Issues</h4>
                <ul>
                    <li><strong>Traceroute shows all timeouts</strong> - ICMP may be blocked by firewall; TCP-based tests may still work</li>
                    <li><strong>DNS failures</strong> - Verify DNS server IPs and that the servers accept queries from the source</li>
                    <li><strong>Throughput tests fail</strong> - Ensure the network share path is accessible and writable, and sufficient disk space exists</li>
                    <li><strong>All ports show filtered</strong> - A firewall between source and destination may be blocking connections</li>
                    <li><strong>NIC info unavailable</strong> - Ensure PowerShell is running with administrator privileges</li>
                </ul>
            </div>
        </div>
    </div>
"@
}

function Build-AboutTab {
    param([hashtable]$Parameters)

    return @"
    <div id="about" class="tab-content" data-tab-title="About">
        <div class="card">
            <h3>About Network Diagnostics Tool</h3>
            <table>
                <tr><th>Property</th><th>Value</th></tr>
                <tr><td>Tool Name</td><td>Network Diagnostics Tool</td></tr>
                <tr><td>Version</td><td>1.0.0</td></tr>
                <tr><td>Platform</td><td>PowerShell 5.1+ / PowerShell 7+</td></tr>
                <tr><td>Report Generated</td><td>$($Parameters.ReportDate)</td></tr>
                <tr><td>Author</td><td>$($Parameters.ReportAuthor)</td></tr>
                <tr><td>Report Title</td><td>$($Parameters.ReportTitle)</td></tr>
            </table>
        </div>

        <div class="card">
            <h3>Diagnostic Modules</h3>
            <table>
                <tr><th>Module</th><th>Description</th></tr>
                <tr><td>Parameter Collection</td><td>Interactive collection of all test parameters with no default assumptions</td></tr>
                <tr><td>Virtualization Diagnostics</td><td>Physical/virtual machine detection, hypervisor identification, vSwitch/vNIC analysis, SR-IOV/RSS/VMQ detection</td></tr>
                <tr><td>Network Path Discovery</td><td>Traceroute with DNS resolution, hop enumeration, and per-hop latency measurement</td></tr>
                <tr><td>DNS Diagnostics</td><td>Forward and reverse DNS lookups against multiple servers with response time measurement</td></tr>
                <tr><td>Latency Diagnostics</td><td>ICMP ping testing with min/max/avg/jitter/stddev calculations and per-hop analysis</td></tr>
                <tr><td>MTU Discovery</td><td>Path MTU detection using Don't Fragment flag with automated refinement</td></tr>
                <tr><td>TCP Connectivity</td><td>Port scanning with connection timing, TLS handshake analysis, and banner grabbing</td></tr>
                <tr><td>Throughput Testing</td><td>File transfer tests using zeroed large files and random small file batches with IOPS measurement</td></tr>
                <tr><td>Network Interface Info</td><td>NIC details (speed, duplex, MTU, errors), adapter statistics, and routing table</td></tr>
                <tr><td>Report Generator</td><td>HTML report with tabbed interface, Chart.js graphs, and PDF-optimized print styling</td></tr>
            </table>
        </div>

        <div class="card">
            <h3>Technologies Used</h3>
            <table>
                <tr><th>Technology</th><th>Purpose</th></tr>
                <tr><td>PowerShell</td><td>Core scripting engine for all diagnostics</td></tr>
                <tr><td>.NET Framework / .NET Core</td><td>TCP socket connections, file I/O, DNS resolution, TLS handshake</td></tr>
                <tr><td>Chart.js 4.x</td><td>Interactive charts and graphs in the HTML report</td></tr>
                <tr><td>CSS Grid / Flexbox</td><td>Responsive report layout with tab navigation</td></tr>
                <tr><td>CSS @media print</td><td>PDF-optimized print stylesheet that linearizes tab content</td></tr>
                <tr><td>WMI/CIM</td><td>System hardware and virtualization detection</td></tr>
            </table>
        </div>

        <div class="card">
            <h3>License</h3>
            <p>This tool is provided as-is for network diagnostic purposes. Use responsibly and only on networks you are authorized to test.</p>
        </div>
    </div>
"@
}

function Build-HTMLFooter {
    return @"
    <script>
    function openTab(evt, tabId) {
        var contents = document.querySelectorAll('.tab-content');
        contents.forEach(function(c) { c.classList.remove('active'); });

        var buttons = document.querySelectorAll('.tab-btn');
        buttons.forEach(function(b) { b.classList.remove('active'); });

        document.getElementById(tabId).classList.add('active');
        if (evt && evt.currentTarget) {
            evt.currentTarget.classList.add('active');
        }
    }
    </script>
</body>
</html>
"@
}

Export-ModuleMember -Function New-DiagnosticReport
