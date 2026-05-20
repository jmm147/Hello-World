function Invoke-VirtualizationDiagnostics {
    <#
    .SYNOPSIS
        Detects whether the source system is physical or virtual, identifies the
        hypervisor type, and gathers virtual-specific network configuration
        including vSwitch, vNIC, SR-IOV, VLAN, and hypervisor host details.
    .PARAMETER MachineType
        User-specified machine type: Physical or Virtual.
    .PARAMETER VirtualizationInfo
        Hashtable of user-provided virtualization details (if virtual).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$MachineType,

        [Parameter()]
        [hashtable]$VirtualizationInfo = @{}
    )

    Write-Host "[Virtualization] Analyzing source system type..." -ForegroundColor Cyan

    $results = @{
        MachineType             = $MachineType
        IsVirtual               = ($MachineType -eq "Virtual")
        DetectedInfo            = @{}
        UserProvidedInfo        = $VirtualizationInfo
        HypervisorHost          = @{}
        VirtualNetworking       = @{}
        AutoDetection           = @{}
        Recommendations         = @()
        StartTime               = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        EndTime                 = $null
    }

    # Auto-detect virtualization indicators from the OS
    try {
        Write-Host "  Running auto-detection checks..." -ForegroundColor Gray

        # WMI/CIM detection
        $computerSystem = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction SilentlyContinue
        if ($computerSystem) {
            $results.AutoDetection.Manufacturer = $computerSystem.Manufacturer
            $results.AutoDetection.Model = $computerSystem.Model
            $results.AutoDetection.SystemType = $computerSystem.SystemType
            $results.AutoDetection.TotalPhysicalMemory = $computerSystem.TotalPhysicalMemory
            $results.AutoDetection.NumberOfProcessors = $computerSystem.NumberOfProcessors
            $results.AutoDetection.NumberOfLogicalProcessors = $computerSystem.NumberOfLogicalProcessors

            # Detect hypervisor from manufacturer/model
            $detectedHypervisor = "Unknown"
            $manufacturer = $computerSystem.Manufacturer.ToLower()
            $model = $computerSystem.Model.ToLower()

            if ($manufacturer -match "vmware" -or $model -match "vmware") {
                $detectedHypervisor = "VMware ESXi"
            }
            elseif ($manufacturer -match "microsoft" -and $model -match "virtual") {
                $detectedHypervisor = "Microsoft Hyper-V"
            }
            elseif ($manufacturer -match "xen" -or $model -match "xen") {
                $detectedHypervisor = "Citrix XenServer / Xen"
            }
            elseif ($manufacturer -match "qemu" -or $model -match "kvm") {
                $detectedHypervisor = "KVM/QEMU"
            }
            elseif ($manufacturer -match "nutanix") {
                $detectedHypervisor = "Nutanix AHV"
            }
            elseif ($manufacturer -match "oracle" -and $model -match "virtualbox") {
                $detectedHypervisor = "Oracle VirtualBox"
            }
            elseif ($manufacturer -match "parallels") {
                $detectedHypervisor = "Parallels"
            }
            elseif ($manufacturer -match "amazon" -or $manufacturer -match "aws") {
                $detectedHypervisor = "AWS (Nitro/Xen)"
            }
            elseif ($manufacturer -match "google") {
                $detectedHypervisor = "Google Cloud Platform"
            }
            elseif ($manufacturer -match "openstack") {
                $detectedHypervisor = "OpenStack"
            }

            $results.AutoDetection.DetectedHypervisor = $detectedHypervisor

            Write-Host "    Manufacturer: $($computerSystem.Manufacturer)" -ForegroundColor DarkGray
            Write-Host "    Model: $($computerSystem.Model)" -ForegroundColor DarkGray
            Write-Host "    Detected hypervisor: $detectedHypervisor" -ForegroundColor DarkGray
        }

        # BIOS detection
        $bios = Get-CimInstance -ClassName Win32_BIOS -ErrorAction SilentlyContinue
        if ($bios) {
            $results.AutoDetection.BIOSVersion = $bios.SMBIOSBIOSVersion
            $results.AutoDetection.BIOSManufacturer = $bios.Manufacturer
            $results.AutoDetection.SerialNumber = $bios.SerialNumber
            Write-Host "    BIOS: $($bios.Manufacturer) - $($bios.SMBIOSBIOSVersion)" -ForegroundColor DarkGray
        }

        # Check for hypervisor presence via processor
        $processor = Get-CimInstance -ClassName Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($processor) {
            $results.AutoDetection.ProcessorName = $processor.Name
            $results.AutoDetection.ProcessorCores = $processor.NumberOfCores
            $results.AutoDetection.VirtualizationFirmwareEnabled = $processor.VirtualizationFirmwareEnabled
            Write-Host "    Processor: $($processor.Name)" -ForegroundColor DarkGray
        }

        # Check systeminfo for hypervisor
        try {
            $hypervisorPresent = (Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction SilentlyContinue).HypervisorPresent
            $results.AutoDetection.HypervisorPresent = $hypervisorPresent
            Write-Host "    Hypervisor present flag: $hypervisorPresent" -ForegroundColor DarkGray
        }
        catch {
            $results.AutoDetection.HypervisorPresent = "Detection failed"
        }
    }
    catch {
        Write-Host "  [WARNING] Auto-detection partial failure: $_" -ForegroundColor Yellow
        $results.AutoDetection.Error = $_.Exception.Message
    }

    # If virtual, gather virtual networking details
    if ($results.IsVirtual) {
        Write-Host "  Gathering virtual networking details..." -ForegroundColor Gray

        # Populate hypervisor host info from user-provided data
        $results.HypervisorHost = @{
            HostName            = if ($VirtualizationInfo.HostName) { $VirtualizationInfo.HostName } else { "Not provided" }
            HostIP              = if ($VirtualizationInfo.HostIP) { $VirtualizationInfo.HostIP } else { "Not provided" }
            HostFQDN            = if ($VirtualizationInfo.HostFQDN) { $VirtualizationInfo.HostFQDN } else { "Not provided" }
            HypervisorType      = if ($VirtualizationInfo.HypervisorType) { $VirtualizationInfo.HypervisorType } else { "Not provided" }
            HypervisorVersion   = if ($VirtualizationInfo.HypervisorVersion) { $VirtualizationInfo.HypervisorVersion } else { "Not provided" }
            ClusterName         = if ($VirtualizationInfo.ClusterName) { $VirtualizationInfo.ClusterName } else { "Not provided" }
            DatacenterName      = if ($VirtualizationInfo.DatacenterName) { $VirtualizationInfo.DatacenterName } else { "Not provided" }
        }

        $results.VirtualNetworking = @{
            vSwitchName         = if ($VirtualizationInfo.vSwitchName) { $VirtualizationInfo.vSwitchName } else { "Not provided" }
            vSwitchType         = if ($VirtualizationInfo.vSwitchType) { $VirtualizationInfo.vSwitchType } else { "Not provided" }
            PortGroupName       = if ($VirtualizationInfo.PortGroupName) { $VirtualizationInfo.PortGroupName } else { "Not provided" }
            VLANID              = if ($VirtualizationInfo.VLANID) { $VirtualizationInfo.VLANID } else { "Not provided" }
            vNICType            = if ($VirtualizationInfo.vNICType) { $VirtualizationInfo.vNICType } else { "Not provided" }
            vNICCount           = if ($VirtualizationInfo.vNICCount) { $VirtualizationInfo.vNICCount } else { "Not provided" }
            TeamingPolicy       = if ($VirtualizationInfo.TeamingPolicy) { $VirtualizationInfo.TeamingPolicy } else { "Not provided" }
            SRIOVEnabled        = if ($VirtualizationInfo.SRIOVEnabled) { $VirtualizationInfo.SRIOVEnabled } else { "Not provided" }
            RSSEnabled          = if ($VirtualizationInfo.RSSEnabled) { $VirtualizationInfo.RSSEnabled } else { "Not provided" }
            PhysicalUplinks     = if ($VirtualizationInfo.PhysicalUplinks) { $VirtualizationInfo.PhysicalUplinks } else { "Not provided" }
            UplinkSpeed         = if ($VirtualizationInfo.UplinkSpeed) { $VirtualizationInfo.UplinkSpeed } else { "Not provided" }
            TrafficShaping      = if ($VirtualizationInfo.TrafficShaping) { $VirtualizationInfo.TrafficShaping } else { "Not provided" }
            JumboFrames         = if ($VirtualizationInfo.JumboFrames) { $VirtualizationInfo.JumboFrames } else { "Not provided" }
        }

        # Auto-detect virtual NIC details from local OS
        try {
            $adapters = Get-NetAdapter -ErrorAction SilentlyContinue
            if ($adapters) {
                $results.VirtualNetworking.DetectedAdapters = @()
                foreach ($adapter in $adapters) {
                    $adapterInfo = @{
                        Name                = $adapter.Name
                        InterfaceDescription = $adapter.InterfaceDescription
                        Status              = $adapter.Status
                        LinkSpeed           = $adapter.LinkSpeed
                        MacAddress          = $adapter.MacAddress
                        DriverVersion       = $adapter.DriverVersion
                        DriverProvider      = $adapter.DriverProvider
                        MtuSize             = $adapter.MtuSize
                    }

                    # Detect virtual NIC type from description
                    $desc = $adapter.InterfaceDescription.ToLower()
                    if ($desc -match "vmxnet3") { $adapterInfo.DetectedVNICType = "VMXNet3" }
                    elseif ($desc -match "vmxnet") { $adapterInfo.DetectedVNICType = "VMXNet" }
                    elseif ($desc -match "e1000") { $adapterInfo.DetectedVNICType = "E1000/E1000E" }
                    elseif ($desc -match "hyper-v") { $adapterInfo.DetectedVNICType = "Hyper-V Synthetic" }
                    elseif ($desc -match "netkvm" -or $desc -match "virtio") { $adapterInfo.DetectedVNICType = "VirtIO" }
                    elseif ($desc -match "paravirtual") { $adapterInfo.DetectedVNICType = "Paravirtual" }
                    elseif ($desc -match "ena") { $adapterInfo.DetectedVNICType = "AWS ENA" }
                    else { $adapterInfo.DetectedVNICType = "Unknown" }

                    $results.VirtualNetworking.DetectedAdapters += $adapterInfo
                    Write-Host "    NIC: $($adapter.Name) - $($adapter.InterfaceDescription) [$($adapterInfo.DetectedVNICType)] @ $($adapter.LinkSpeed)" -ForegroundColor DarkGray
                }
            }

            # Check for SR-IOV capable adapters
            try {
                $sriovAdapters = Get-NetAdapterSriov -ErrorAction SilentlyContinue
                if ($sriovAdapters) {
                    $results.VirtualNetworking.DetectedSRIOV = @()
                    foreach ($sriov in $sriovAdapters) {
                        $results.VirtualNetworking.DetectedSRIOV += @{
                            Name    = $sriov.Name
                            Enabled = $sriov.Enabled
                            NumVFs  = $sriov.NumVFs
                        }
                        Write-Host "    SR-IOV: $($sriov.Name) - Enabled: $($sriov.Enabled), VFs: $($sriov.NumVFs)" -ForegroundColor DarkGray
                    }
                }
            }
            catch {
                $results.VirtualNetworking.SRIOVDetectionNote = "SR-IOV detection not available"
            }

            # Check RSS (Receive Side Scaling) status
            try {
                $rssAdapters = Get-NetAdapterRss -ErrorAction SilentlyContinue
                if ($rssAdapters) {
                    $results.VirtualNetworking.DetectedRSS = @()
                    foreach ($rss in $rssAdapters) {
                        $results.VirtualNetworking.DetectedRSS += @{
                            Name    = $rss.Name
                            Enabled = $rss.Enabled
                            NumberOfReceiveQueues = $rss.NumberOfReceiveQueues
                        }
                        Write-Host "    RSS: $($rss.Name) - Enabled: $($rss.Enabled), Queues: $($rss.NumberOfReceiveQueues)" -ForegroundColor DarkGray
                    }
                }
            }
            catch {
                $results.VirtualNetworking.RSSDetectionNote = "RSS detection not available"
            }

            # Check VMQ (Virtual Machine Queue)
            try {
                $vmqAdapters = Get-NetAdapterVmq -ErrorAction SilentlyContinue
                if ($vmqAdapters) {
                    $results.VirtualNetworking.DetectedVMQ = @()
                    foreach ($vmq in $vmqAdapters) {
                        $results.VirtualNetworking.DetectedVMQ += @{
                            Name    = $vmq.Name
                            Enabled = $vmq.Enabled
                        }
                        Write-Host "    VMQ: $($vmq.Name) - Enabled: $($vmq.Enabled)" -ForegroundColor DarkGray
                    }
                }
            }
            catch {
                $results.VirtualNetworking.VMQDetectionNote = "VMQ detection not available"
            }
        }
        catch {
            Write-Host "  [WARNING] Virtual adapter detection error: $_" -ForegroundColor Yellow
        }

        # Generate recommendations for virtual networking
        Write-Host "  Generating virtual network recommendations..." -ForegroundColor Gray

        if ($VirtualizationInfo.vNICType -and $VirtualizationInfo.vNICType -ne "VMXNet3" -and
            $results.AutoDetection.DetectedHypervisor -match "VMware") {
            $results.Recommendations += "Consider upgrading to VMXNet3 adapter for optimal VMware performance."
        }

        if ($VirtualizationInfo.SRIOVEnabled -eq "No") {
            $results.Recommendations += "SR-IOV is disabled. Enabling SR-IOV can significantly reduce latency and CPU overhead for network I/O."
        }

        if ($VirtualizationInfo.JumboFrames -eq "No" -or $VirtualizationInfo.JumboFrames -eq "Disabled") {
            $results.Recommendations += "Jumbo frames are disabled. For large file transfers, enabling jumbo frames (MTU 9000) end-to-end can improve throughput."
        }

        if ($VirtualizationInfo.TrafficShaping -and $VirtualizationInfo.TrafficShaping -ne "None" -and $VirtualizationInfo.TrafficShaping -ne "Disabled") {
            $results.Recommendations += "Traffic shaping is configured ($($VirtualizationInfo.TrafficShaping)). This may limit throughput - verify bandwidth caps match expectations."
        }
    }
    else {
        Write-Host "  Source is physical - skipping virtual networking analysis." -ForegroundColor Gray

        # Still gather basic hardware info
        try {
            $adapters = Get-NetAdapter -ErrorAction SilentlyContinue
            if ($adapters) {
                $results.DetectedInfo.PhysicalAdapters = @()
                foreach ($adapter in $adapters) {
                    $results.DetectedInfo.PhysicalAdapters += @{
                        Name                = $adapter.Name
                        InterfaceDescription = $adapter.InterfaceDescription
                        Status              = $adapter.Status
                        LinkSpeed           = $adapter.LinkSpeed
                        MacAddress          = $adapter.MacAddress
                        MtuSize             = $adapter.MtuSize
                        FullDuplex          = $adapter.FullDuplex
                    }
                    Write-Host "    NIC: $($adapter.Name) - $($adapter.InterfaceDescription) @ $($adapter.LinkSpeed)" -ForegroundColor DarkGray
                }
            }
        }
        catch {
            Write-Host "  [WARNING] Physical adapter detection error: $_" -ForegroundColor Yellow
        }
    }

    $results.EndTime = Get-Date -Format "yyyy-MM-dd HH:mm:ss"

    Write-Host "[Virtualization] Analysis complete. Type: $MachineType" -ForegroundColor Cyan
    return $results
}

Export-ModuleMember -Function Invoke-VirtualizationDiagnostics
