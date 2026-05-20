function Get-DiagnosticParameters {
    <#
    .SYNOPSIS
        Collects all parameters required for network diagnostics from the user.
        No default values or assumptions are made - every value must be explicitly provided.
    .DESCRIPTION
        Interactively prompts the user for all configuration values needed to run
        the full network diagnostics suite. Returns a hashtable of all parameters.
    #>
    [CmdletBinding()]
    param()

    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "       Network Diagnostics Tool - Parameter Collection       " -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "All values must be provided. No defaults will be assumed." -ForegroundColor Yellow
    Write-Host ""

    $params = @{}

    # --- Source Configuration ---
    Write-Host "--- Source Configuration ---" -ForegroundColor Green
    $params.SourceHostname = Read-MandatoryInput -Prompt "Source Hostname"
    $params.SourceIP = Read-MandatoryInput -Prompt "Source IP Address"
    $params.SourceSubnetMask = Read-MandatoryInput -Prompt "Source Subnet Mask (e.g. 255.255.255.0)"
    $params.SourceGateway = Read-MandatoryInput -Prompt "Source Default Gateway IP"
    $params.SourceFQDN = Read-MandatoryInput -Prompt "Source FQDN"
    $params.SourceNICName = Read-MandatoryInput -Prompt "Source Network Interface Name (e.g. Ethernet0)"
    $params.SourceNICSpeed = Read-MandatoryInput -Prompt "Source NIC Speed (e.g. 1Gbps, 10Gbps)"
    $params.SourceOS = Read-MandatoryInput -Prompt "Source Operating System (e.g. Windows Server 2022)"
    Write-Host ""

    # --- Source Machine Type (Physical / Virtual) ---
    Write-Host "--- Source Machine Type ---" -ForegroundColor Green
    $params.SourceMachineType = Read-MandatoryInput -Prompt "Is the source machine Physical or Virtual? (Physical/Virtual)"

    $params.VirtualizationInfo = @{}
    if ($params.SourceMachineType -eq "Virtual") {
        Write-Host ""
        Write-Host "  Virtual machine detected - collecting hypervisor and virtual networking details." -ForegroundColor Yellow
        Write-Host ""

        Write-Host "  --- Hypervisor Host Details ---" -ForegroundColor Cyan
        $params.VirtualizationInfo.HypervisorType = Read-MandatoryInput -Prompt "  Hypervisor Type (VMware ESXi/Hyper-V/KVM/Xen/Nutanix AHV/Other)"
        $params.VirtualizationInfo.HypervisorVersion = Read-MandatoryInput -Prompt "  Hypervisor Version (e.g. 8.0 U2, 2022)"
        $params.VirtualizationInfo.HostName = Read-MandatoryInput -Prompt "  Hypervisor Host Name"
        $params.VirtualizationInfo.HostIP = Read-MandatoryInput -Prompt "  Hypervisor Host Management IP"
        $params.VirtualizationInfo.HostFQDN = Read-MandatoryInput -Prompt "  Hypervisor Host FQDN"
        $params.VirtualizationInfo.ClusterName = Read-MandatoryInput -Prompt "  Cluster Name (if applicable, enter N/A if none)"
        $params.VirtualizationInfo.DatacenterName = Read-MandatoryInput -Prompt "  Datacenter/Site Name"
        Write-Host ""

        Write-Host "  --- Virtual Network Configuration ---" -ForegroundColor Cyan
        $params.VirtualizationInfo.vSwitchName = Read-MandatoryInput -Prompt "  Virtual Switch Name (e.g. vSwitch0, DSwitch-Prod)"
        $params.VirtualizationInfo.vSwitchType = Read-MandatoryInput -Prompt "  Virtual Switch Type (Standard/Distributed/Open vSwitch/Other)"
        $params.VirtualizationInfo.PortGroupName = Read-MandatoryInput -Prompt "  Port Group / Virtual Network Name"
        $params.VirtualizationInfo.VLANID = Read-MandatoryInput -Prompt "  VLAN ID (e.g. 100, Trunk, None)"
        $params.VirtualizationInfo.vNICType = Read-MandatoryInput -Prompt "  Virtual NIC Type (VMXNet3/E1000E/VirtIO/Hyper-V Synthetic/Other)"
        $params.VirtualizationInfo.vNICCount = Read-MandatoryInput -Prompt "  Number of vNICs assigned to this VM"
        $params.VirtualizationInfo.TeamingPolicy = Read-MandatoryInput -Prompt "  NIC Teaming/Failover Policy (Active-Active/Active-Standby/LACP/None/Other)"
        $params.VirtualizationInfo.SRIOVEnabled = Read-MandatoryInput -Prompt "  SR-IOV Enabled? (Yes/No/Unknown)"
        $params.VirtualizationInfo.RSSEnabled = Read-MandatoryInput -Prompt "  RSS (Receive Side Scaling) Enabled? (Yes/No/Unknown)"
        $params.VirtualizationInfo.PhysicalUplinks = Read-MandatoryInput -Prompt "  Number of Physical Uplinks on vSwitch"
        $params.VirtualizationInfo.UplinkSpeed = Read-MandatoryInput -Prompt "  Physical Uplink Speed (e.g. 1Gbps, 10Gbps, 25Gbps)"
        $params.VirtualizationInfo.TrafficShaping = Read-MandatoryInput -Prompt "  Traffic Shaping Policy (None/Ingress/Egress/Both - specify bandwidth if applicable)"
        $params.VirtualizationInfo.JumboFrames = Read-MandatoryInput -Prompt "  Jumbo Frames Enabled? (Yes/No - specify MTU if Yes e.g. Yes-9000)"
    }
    Write-Host ""

    # --- Destination Configuration ---
    Write-Host "--- Destination Configuration ---" -ForegroundColor Green
    $params.DestinationHostname = Read-MandatoryInput -Prompt "Destination Hostname"
    $params.DestinationIP = Read-MandatoryInput -Prompt "Destination IP Address"
    $params.DestinationFQDN = Read-MandatoryInput -Prompt "Destination FQDN"
    $params.DestinationSubnetMask = Read-MandatoryInput -Prompt "Destination Subnet Mask (e.g. 255.255.255.0)"
    $params.DestinationGateway = Read-MandatoryInput -Prompt "Destination Default Gateway IP"
    $params.DestinationType = Read-MandatoryInput -Prompt "Destination Type (e.g. Server, NAS, Cloud Endpoint, Other)"
    $params.DestinationMachineType = Read-MandatoryInput -Prompt "Is the destination machine Physical or Virtual? (Physical/Virtual/Unknown)"

    $params.DestinationVirtualizationInfo = @{}
    if ($params.DestinationMachineType -eq "Virtual") {
        Write-Host ""
        Write-Host "  Virtual destination - collecting virtualization details." -ForegroundColor Yellow
        $params.DestinationVirtualizationInfo.HypervisorType = Read-MandatoryInput -Prompt "  Destination Hypervisor Type (VMware ESXi/Hyper-V/KVM/Xen/Other)"
        $params.DestinationVirtualizationInfo.HostName = Read-MandatoryInput -Prompt "  Destination Hypervisor Host Name"
        $params.DestinationVirtualizationInfo.vSwitchName = Read-MandatoryInput -Prompt "  Destination Virtual Switch Name"
        $params.DestinationVirtualizationInfo.VLANID = Read-MandatoryInput -Prompt "  Destination VLAN ID"
        $params.DestinationVirtualizationInfo.vNICType = Read-MandatoryInput -Prompt "  Destination vNIC Type"
        $params.DestinationVirtualizationInfo.SRIOVEnabled = Read-MandatoryInput -Prompt "  Destination SR-IOV Enabled? (Yes/No/Unknown)"
    }
    Write-Host ""

    # --- Network Devices in Path ---
    Write-Host "--- Network Devices in Path ---" -ForegroundColor Green
    Write-Host "Enter details for each network device between source and destination." -ForegroundColor Yellow
    Write-Host "Device types: Switch, Firewall, Fabric Switch, Router, Load Balancer, Other" -ForegroundColor Yellow
    $params.NetworkDevices = @()

    $deviceCount = Read-MandatoryInput -Prompt "How many network devices are in the path"
    $deviceCountInt = [int]$deviceCount

    for ($i = 1; $i -le $deviceCountInt; $i++) {
        Write-Host ""
        Write-Host "  Device $i of $deviceCountInt" -ForegroundColor Cyan
        $device = @{}
        $device.Order = $i
        $device.Name = Read-MandatoryInput -Prompt "  Device $i - Name"
        $device.Type = Read-MandatoryInput -Prompt "  Device $i - Type (Switch/Firewall/Fabric Switch/Router/Load Balancer/Other)"
        $device.FQDN = Read-MandatoryInput -Prompt "  Device $i - FQDN"
        $device.ManagementIP = Read-MandatoryInput -Prompt "  Device $i - Management IP Address"
        $device.InterfaceIP = Read-MandatoryInput -Prompt "  Device $i - Interface IP (in the path)"
        $device.Gateway = Read-MandatoryInput -Prompt "  Device $i - Gateway IP"
        $device.SubnetMask = Read-MandatoryInput -Prompt "  Device $i - Subnet Mask"
        $device.Make = Read-MandatoryInput -Prompt "  Device $i - Make/Manufacturer"
        $device.Model = Read-MandatoryInput -Prompt "  Device $i - Model"
        $device.InterfaceSpeed = Read-MandatoryInput -Prompt "  Device $i - Interface Speed (e.g. 1Gbps, 10Gbps)"
        $device.Notes = Read-OptionalInput -Prompt "  Device $i - Additional Notes (optional, press Enter to skip)"

        $params.NetworkDevices += $device
    }
    Write-Host ""

    # --- DNS Configuration ---
    Write-Host "--- DNS Configuration ---" -ForegroundColor Green
    $dnsServerCount = Read-MandatoryInput -Prompt "How many DNS servers to test"
    $dnsServerCountInt = [int]$dnsServerCount
    $params.DNSServers = @()
    for ($i = 1; $i -le $dnsServerCountInt; $i++) {
        $dns = @{}
        $dns.IP = Read-MandatoryInput -Prompt "  DNS Server $i - IP Address"
        $dns.Name = Read-MandatoryInput -Prompt "  DNS Server $i - Name/Label"
        $params.DNSServers += $dns
    }
    $params.DNSLookupNames = @()
    $dnsLookupCount = Read-MandatoryInput -Prompt "How many hostnames/FQDNs to resolve during DNS testing"
    $dnsLookupCountInt = [int]$dnsLookupCount
    for ($i = 1; $i -le $dnsLookupCountInt; $i++) {
        $params.DNSLookupNames += Read-MandatoryInput -Prompt "  Hostname/FQDN $i to resolve"
    }
    Write-Host ""

    # --- Latency & Packet Loss Configuration ---
    Write-Host "--- Latency & Packet Loss Configuration ---" -ForegroundColor Green
    $params.PingCount = [int](Read-MandatoryInput -Prompt "Number of ICMP pings to send")
    $params.PingTimeout = [int](Read-MandatoryInput -Prompt "Ping timeout in milliseconds")
    $params.PingPacketSize = [int](Read-MandatoryInput -Prompt "Ping packet size in bytes (e.g. 32, 64, 1472)")
    Write-Host ""

    # --- MTU Configuration ---
    Write-Host "--- MTU Configuration ---" -ForegroundColor Green
    $params.MTUTestStart = [int](Read-MandatoryInput -Prompt "MTU test start size in bytes (e.g. 1500)")
    $params.MTUTestEnd = [int](Read-MandatoryInput -Prompt "MTU test minimum size in bytes (e.g. 576)")
    $params.MTUTestStep = [int](Read-MandatoryInput -Prompt "MTU test step/decrement size in bytes (e.g. 10)")
    $params.MTUTestTimeout = [int](Read-MandatoryInput -Prompt "MTU test timeout in milliseconds")
    Write-Host ""

    # --- TCP Connectivity Configuration ---
    Write-Host "--- TCP Connectivity Configuration ---" -ForegroundColor Green
    $portCount = Read-MandatoryInput -Prompt "How many TCP ports to test on the destination"
    $portCountInt = [int]$portCount
    $params.TCPPorts = @()
    for ($i = 1; $i -le $portCountInt; $i++) {
        $port = @{}
        $port.Port = [int](Read-MandatoryInput -Prompt "  Port $i - Port number")
        $port.ServiceName = Read-MandatoryInput -Prompt "  Port $i - Service name/description (e.g. HTTP, SMB, RDP)"
        $params.TCPPorts += $port
    }
    $params.TCPTimeout = [int](Read-MandatoryInput -Prompt "TCP connection timeout in milliseconds")
    Write-Host ""

    # --- Throughput Testing Configuration ---
    Write-Host "--- Throughput Testing Configuration ---" -ForegroundColor Green
    Write-Host "Throughput tests use file transfers to measure actual network throughput." -ForegroundColor Yellow
    $params.ThroughputSharePath = Read-MandatoryInput -Prompt "UNC path to network share for throughput testing (e.g. \\server\share)"
    $params.ThroughputLocalTempPath = Read-MandatoryInput -Prompt "Local temporary path for test files (e.g. C:\Temp\NetDiag)"

    Write-Host ""
    Write-Host "  Single Large File Tests (zeroed files):" -ForegroundColor Cyan
    $largeFileCount = Read-MandatoryInput -Prompt "  How many large file sizes to test"
    $largeFileCountInt = [int]$largeFileCount
    $params.LargeFileSizesGB = @()
    for ($i = 1; $i -le $largeFileCountInt; $i++) {
        $params.LargeFileSizesGB += [double](Read-MandatoryInput -Prompt "    File $i - Size in GB (e.g. 1, 2, 4)")
    }

    Write-Host ""
    Write-Host "  Multiple Small File Tests (random data files):" -ForegroundColor Cyan
    $smallFileBatchCount = Read-MandatoryInput -Prompt "  How many small file batch tests to run"
    $smallFileBatchCountInt = [int]$smallFileBatchCount
    $params.SmallFileBatches = @()
    for ($i = 1; $i -le $smallFileBatchCountInt; $i++) {
        $batch = @{}
        $batch.FileCount = [int](Read-MandatoryInput -Prompt "    Batch $i - Number of files (e.g. 10000, 100000)")
        $batch.MinSizeKB = [int](Read-MandatoryInput -Prompt "    Batch $i - Minimum file size in KB (e.g. 1)")
        $batch.MaxSizeKB = [int](Read-MandatoryInput -Prompt "    Batch $i - Maximum file size in KB (e.g. 1024)")
        $params.SmallFileBatches += $batch
    }
    Write-Host ""

    # --- Traceroute Configuration ---
    Write-Host "--- Traceroute Configuration ---" -ForegroundColor Green
    $params.TracerouteMaxHops = [int](Read-MandatoryInput -Prompt "Maximum hops for traceroute")
    $params.TracerouteTimeout = [int](Read-MandatoryInput -Prompt "Traceroute timeout per hop in milliseconds")
    Write-Host ""

    # --- Report Configuration ---
    Write-Host "--- Report Configuration ---" -ForegroundColor Green
    $params.ReportOutputPath = Read-MandatoryInput -Prompt "Full path for HTML report output (e.g. C:\Reports\NetworkDiag.html)"
    $params.ReportTitle = Read-MandatoryInput -Prompt "Report title"
    $params.ReportAuthor = Read-MandatoryInput -Prompt "Report author name"
    $params.ReportDate = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    Write-Host ""

    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "       Parameter collection complete. Starting tests...      " -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host ""

    return $params
}

function Read-MandatoryInput {
    <#
    .SYNOPSIS
        Reads a mandatory input from the user. Will not accept empty values.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Prompt
    )

    do {
        $value = Read-Host -Prompt $Prompt
        if ([string]::IsNullOrWhiteSpace($value)) {
            Write-Host "  This value is required. Please enter a value." -ForegroundColor Red
        }
    } while ([string]::IsNullOrWhiteSpace($value))

    return $value.Trim()
}

function Read-OptionalInput {
    <#
    .SYNOPSIS
        Reads an optional input from the user. Accepts empty values.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Prompt
    )

    $value = Read-Host -Prompt $Prompt
    if ([string]::IsNullOrWhiteSpace($value)) {
        return ""
    }
    return $value.Trim()
}

Export-ModuleMember -Function Get-DiagnosticParameters, Read-MandatoryInput, Read-OptionalInput
