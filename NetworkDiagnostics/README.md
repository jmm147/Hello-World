# Network Diagnostics Tool

A comprehensive PowerShell-based network diagnostics tool that identifies bottlenecks and deficiencies between a source and destination system. Generates an interactive HTML report with tabbed sections, Chart.js graphs, and PDF export support.

## Features

### Diagnostic Modules
- **Virtualization Detection** — Identifies physical vs. virtual machines; for VMs, captures hypervisor host details, vSwitch/vNIC configuration, SR-IOV/RSS/VMQ status, and generates optimization recommendations
- **Network Path Discovery** — Traceroute with DNS resolution and per-hop latency measurement
- **DNS Analysis** — Forward and reverse lookups across multiple DNS servers with response time comparison
- **Latency & Packet Loss** — ICMP ping testing with min/max/avg/jitter/standard deviation and per-hop analysis
- **MTU Discovery** — Path MTU detection using Don't Fragment flag with automated size refinement
- **TCP Connectivity** — Port reachability testing with connection timing, TLS handshake analysis, and banner grabbing
- **Throughput Testing** — File transfer performance using:
  - Single large zeroed files (configurable sizes, e.g. 1GB, 2GB, 4GB)
  - Multiple small random files in batches (e.g. 10,000 or 100,000 files of 1KB–1MB)
  - Measures MB/s, Gbps, and IOPS
- **Network Interface** — NIC details (speed, duplex, driver, MTU, error counters) and routing table

### Report Output
- **Interactive HTML** with tabbed navigation
- **Chart.js graphs** for latency, throughput, DNS response times, MTU, TCP connectivity
- **Network topology diagram** on the Overview tab showing source → devices → destination
- **PDF export** via browser Print-to-PDF with CSS `@media print` (tabs expand to sequential sections)
- **No default values** — every parameter is explicitly collected from the user

### Report Tabs
| Tab | Content |
|-----|---------|
| Overview | Network topology diagram, source/destination details, device inventory |
| Virtualization | Hypervisor host, vSwitch, vNIC, SR-IOV, recommendations (VM sources only) |
| Network Path | Traceroute hop table and latency chart |
| DNS Analysis | Server comparison, forward/reverse lookups, response time chart |
| Latency & Packet Loss | Ping statistics, time-series chart, per-hop comparison |
| MTU Analysis | Path MTU result, test detail table, pass/fail chart |
| TCP Connectivity | Port status, connection times, TLS details, chart |
| Throughput | Large file transfer speeds, small file IOPS, comparison charts |
| Network Interface | NIC configuration, statistics, routing table |
| User Guide | How to run the tool, interpret results, and export to PDF |
| About | Version info, module descriptions, technologies used |

## Requirements

- **PowerShell** 5.1+ (Windows PowerShell) or PowerShell 7+ (cross-platform)
- **Administrator privileges** recommended (required for NIC statistics, routing info, some advanced detection)
- **Network share access** for throughput testing
- **Disk space** for test file generation (up to the largest configured file size)

## Quick Start

```powershell
# 1. Clone or download the NetworkDiagnostics folder

# 2. Open PowerShell as Administrator

# 3. Navigate to the tool directory
cd C:\Path\To\NetworkDiagnostics

# 4. Run the tool (interactive mode)
.\Invoke-NetworkDiagnostics.ps1

# 5. Follow the prompts to enter all values
#    (No defaults are assumed — every value must be provided)

# 6. Wait for diagnostics to complete

# 7. Open the generated HTML report in a browser
```

### Using a Config File

You can skip interactive prompts by providing a pre-configured JSON file:

```powershell
.\Invoke-NetworkDiagnostics.ps1 -ConfigFile "C:\config\myparams.json"
```

See `SampleConfig.json` for the expected JSON structure.

## Directory Structure

```
NetworkDiagnostics/
├── Invoke-NetworkDiagnostics.ps1      # Main entry point
├── Modules/
│   ├── ParameterCollection.psm1       # Interactive parameter collection
│   ├── VirtualizationDiagnostics.psm1 # Physical/VM detection & analysis
│   ├── NetworkPathDiscovery.psm1      # Traceroute, NIC info, routing
│   ├── DNSDiagnostics.psm1            # DNS forward/reverse lookups
│   ├── LatencyDiagnostics.psm1        # ICMP ping testing
│   ├── MTUDiagnostics.psm1            # Path MTU discovery
│   ├── TCPDiagnostics.psm1            # TCP port connectivity
│   ├── ThroughputTesting.psm1         # File transfer throughput tests
│   └── ReportGenerator.psm1           # HTML report generation
└── README.md
```

## Physical vs. Virtual Machine Detection

When the source system is identified as a virtual machine, the tool:

1. **Collects hypervisor details** — host name, IP, FQDN, hypervisor type/version, cluster, datacenter
2. **Documents virtual networking** — vSwitch name/type, port group, VLAN ID, vNIC type, teaming policy
3. **Checks performance features** — SR-IOV, RSS, VMQ, jumbo frames, traffic shaping
4. **Auto-detects from OS** — Uses WMI/CIM to identify VMware, Hyper-V, KVM, Xen, Nutanix, AWS, GCP
5. **Generates recommendations** — Suggests optimizations (e.g., upgrade to VMXNet3, enable SR-IOV)
6. **Shows hypervisor in topology** — The Overview diagram includes the hypervisor host node

## Throughput Testing

### Large File Tests (Zeroed Files)
- Creates zeroed files of specified sizes (e.g., 1GB, 2GB, 4GB)
- Copies to/from the network share
- Measures sequential read/write throughput in **MB/s** and **Gbps**

### Small File Tests (Random Data)
- Generates batches of random files (e.g., 10,000 files of 1KB–1MB)
- Copies to/from the network share
- Measures throughput (**MB/s**) and **IOPS**
- Reveals filesystem metadata overhead and small-packet performance

## PDF Export

The HTML report includes a "Export to PDF" button that triggers the browser's print dialog. The CSS `@media print` stylesheet:
- Hides the tab navigation bar
- Expands all tab content sequentially
- Adds section headers for each tab
- Optimizes charts and tables for print
- Handles page breaks automatically

## Network Device Types Supported

The tool documents these device types in the network path:
- **Switch** — Layer 2/3 switches
- **Firewall** — Network firewalls and security appliances
- **Fabric Switch** — SAN/fabric interconnects (e.g., Cisco Nexus, Brocade)
- **Router** — Layer 3 routers
- **Load Balancer** — Application delivery controllers (e.g., F5, Citrix ADC)
- **Other** — Any other network device type

For each device: Name, Type, FQDN, Management IP, Interface IP, Gateway, Subnet, Make/Model, Interface Speed, and optional notes.

## License

See [LICENSE](../LICENSE) for details.
