function Invoke-NetworkPathDiscovery {
    <#
    .SYNOPSIS
        Performs network path discovery using traceroute to identify all hops
        between source and destination.
    .PARAMETER DestinationIP
        The destination IP address to trace.
    .PARAMETER MaxHops
        Maximum number of hops to trace.
    .PARAMETER TimeoutMs
        Timeout per hop in milliseconds.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$DestinationIP,

        [Parameter(Mandatory)]
        [int]$MaxHops,

        [Parameter(Mandatory)]
        [int]$TimeoutMs
    )

    Write-Host "[Traceroute] Tracing route to $DestinationIP (max $MaxHops hops, ${TimeoutMs}ms timeout)..." -ForegroundColor Cyan

    $results = @{
        DestinationIP = $DestinationIP
        MaxHops       = $MaxHops
        TimeoutMs     = $TimeoutMs
        Hops          = @()
        StartTime     = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        EndTime       = $null
        TotalHops     = 0
        Completed     = $false
    }

    try {
        if ($PSVersionTable.PSVersion.Major -ge 6 -or (Get-Command Test-Connection -ErrorAction SilentlyContinue)) {
            $traceResults = Test-Connection -TargetName $DestinationIP -Traceroute -MaxHops $MaxHops -TimeoutSeconds ([math]::Ceiling($TimeoutMs / 1000)) -ErrorAction SilentlyContinue

            if ($traceResults) {
                $hopNumber = 0
                foreach ($hop in $traceResults) {
                    $hopNumber++
                    $hopData = @{
                        HopNumber  = $hopNumber
                        IPAddress  = if ($hop.Reply -and $hop.Reply.Address) { $hop.Reply.Address.ToString() }
                                     elseif ($hop.Address) { $hop.Address.ToString() }
                                     else { "*" }
                        Hostname   = ""
                        Status     = if ($hop.Reply -and $hop.Reply.Status) { $hop.Reply.Status.ToString() }
                                     elseif ($hop.Status) { $hop.Status.ToString() }
                                     else { "TimedOut" }
                        RoundtripMs = if ($hop.Reply -and $hop.Reply.RoundtripTime) { $hop.Reply.RoundtripTime }
                                      elseif ($hop.Latency) { $hop.Latency }
                                      else { -1 }
                    }

                    if ($hopData.IPAddress -ne "*") {
                        try {
                            $dnsResult = [System.Net.Dns]::GetHostEntry($hopData.IPAddress)
                            $hopData.Hostname = $dnsResult.HostName
                        }
                        catch {
                            $hopData.Hostname = "N/A"
                        }
                    }
                    else {
                        $hopData.Hostname = "Request timed out"
                    }

                    $results.Hops += $hopData
                    $statusDisplay = if ($hopData.RoundtripMs -ge 0) { "$($hopData.RoundtripMs)ms" } else { "*" }
                    Write-Host "  Hop $hopNumber`: $($hopData.IPAddress) ($($hopData.Hostname)) - $statusDisplay" -ForegroundColor Gray
                }

                $results.Completed = $true
            }
        }

        if ($results.Hops.Count -eq 0) {
            Write-Host "  Using legacy tracert command..." -ForegroundColor Yellow
            $tracertOutput = & tracert -d -h $MaxHops -w $TimeoutMs $DestinationIP 2>&1

            $hopNumber = 0
            foreach ($line in $tracertOutput) {
                if ($line -match '^\s*(\d+)\s+') {
                    $hopNumber++
                    $hopData = @{
                        HopNumber   = $hopNumber
                        IPAddress   = "*"
                        Hostname    = ""
                        Status      = "Unknown"
                        RoundtripMs = -1
                    }

                    if ($line -match '(\d+\.+\d+\.+\d+\.+\d+)') {
                        $hopData.IPAddress = $Matches[1]
                        $hopData.Status = "Success"

                        try {
                            $dnsResult = [System.Net.Dns]::GetHostEntry($hopData.IPAddress)
                            $hopData.Hostname = $dnsResult.HostName
                        }
                        catch {
                            $hopData.Hostname = "N/A"
                        }
                    }

                    if ($line -match '(\d+)\s*ms') {
                        $hopData.RoundtripMs = [int]$Matches[1]
                    }

                    if ($line -match '\*\s+\*\s+\*') {
                        $hopData.Status = "TimedOut"
                        $hopData.Hostname = "Request timed out"
                    }

                    $results.Hops += $hopData
                    $statusDisplay = if ($hopData.RoundtripMs -ge 0) { "$($hopData.RoundtripMs)ms" } else { "*" }
                    Write-Host "  Hop $hopNumber`: $($hopData.IPAddress) ($($hopData.Hostname)) - $statusDisplay" -ForegroundColor Gray
                }
            }

            $results.Completed = ($results.Hops.Count -gt 0)
        }
    }
    catch {
        Write-Host "  [ERROR] Traceroute failed: $_" -ForegroundColor Red
        $results.Error = $_.Exception.Message
    }

    $results.TotalHops = $results.Hops.Count
    $results.EndTime = Get-Date -Format "yyyy-MM-dd HH:mm:ss"

    Write-Host "[Traceroute] Complete. $($results.TotalHops) hops discovered." -ForegroundColor Cyan
    return $results
}

function Get-NetworkInterfaceInfo {
    <#
    .SYNOPSIS
        Retrieves detailed information about the local network interface.
    .PARAMETER InterfaceName
        The name of the network interface to query.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$InterfaceName
    )

    Write-Host "[NIC Info] Gathering network interface details for '$InterfaceName'..." -ForegroundColor Cyan

    $nicInfo = @{
        InterfaceName  = $InterfaceName
        Details        = @{}
        Statistics     = @{}
        StartTime      = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    }

    try {
        $adapter = Get-NetAdapter -Name $InterfaceName -ErrorAction SilentlyContinue
        if ($adapter) {
            $nicInfo.Details = @{
                Name              = $adapter.Name
                InterfaceDescription = $adapter.InterfaceDescription
                Status            = $adapter.Status
                MacAddress        = $adapter.MacAddress
                LinkSpeed         = $adapter.LinkSpeed
                MediaType         = $adapter.MediaType
                DriverVersion     = $adapter.DriverVersion
                DriverProvider    = $adapter.DriverProvider
                MtuSize           = $adapter.MtuSize
                FullDuplex        = $adapter.FullDuplex
                MediaConnectionState = $adapter.MediaConnectionState
            }

            $stats = Get-NetAdapterStatistics -Name $InterfaceName -ErrorAction SilentlyContinue
            if ($stats) {
                $nicInfo.Statistics = @{
                    ReceivedBytes          = $stats.ReceivedBytes
                    SentBytes              = $stats.SentBytes
                    ReceivedUnicastPackets  = $stats.ReceivedUnicastPackets
                    SentUnicastPackets      = $stats.SentUnicastPackets
                    ReceivedDiscards        = $stats.ReceivedPacketErrors
                    OutboundDiscards        = $stats.OutboundDiscards
                    ReceivedErrors          = $stats.ReceivedPacketErrors
                    OutboundErrors          = $stats.OutboundPacketErrors
                }
            }

            Write-Host "  Interface: $($adapter.InterfaceDescription)" -ForegroundColor Gray
            Write-Host "  Speed: $($adapter.LinkSpeed), Duplex: $($adapter.FullDuplex)" -ForegroundColor Gray
            Write-Host "  MAC: $($adapter.MacAddress)" -ForegroundColor Gray
        }
        else {
            Write-Host "  [WARNING] Adapter '$InterfaceName' not found. Trying WMI fallback..." -ForegroundColor Yellow
            $wmiAdapter = Get-CimInstance -ClassName Win32_NetworkAdapterConfiguration -Filter "Description LIKE '%$InterfaceName%'" -ErrorAction SilentlyContinue
            if ($wmiAdapter) {
                $nicInfo.Details = @{
                    Description    = $wmiAdapter.Description
                    DHCPEnabled    = $wmiAdapter.DHCPEnabled
                    IPAddress      = ($wmiAdapter.IPAddress -join ", ")
                    MACAddress     = $wmiAdapter.MACAddress
                    DNSServers     = ($wmiAdapter.DNSServerSearchOrder -join ", ")
                    DNSDomain      = $wmiAdapter.DNSDomain
                }
            }
        }
    }
    catch {
        Write-Host "  [ERROR] Failed to get NIC info: $_" -ForegroundColor Red
        $nicInfo.Error = $_.Exception.Message
    }

    Write-Host "[NIC Info] Complete." -ForegroundColor Cyan
    return $nicInfo
}

function Get-RoutingInfo {
    <#
    .SYNOPSIS
        Retrieves routing table information relevant to the destination.
    .PARAMETER DestinationIP
        The destination IP to find the route for.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$DestinationIP
    )

    Write-Host "[Routing] Gathering routing information for $DestinationIP..." -ForegroundColor Cyan

    $routeInfo = @{
        DestinationIP = $DestinationIP
        Routes        = @()
        BestRoute     = $null
        StartTime     = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    }

    try {
        $bestRoute = Find-NetRoute -RemoteIPAddress $DestinationIP -ErrorAction SilentlyContinue
        if ($bestRoute) {
            $routeInfo.BestRoute = @{
                InterfaceAlias    = $bestRoute[0].InterfaceAlias
                InterfaceIndex    = $bestRoute[0].InterfaceIndex
                NextHop           = if ($bestRoute.Count -gt 1) { $bestRoute[1].NextHop } else { "Direct" }
                DestinationPrefix = if ($bestRoute.Count -gt 1) { $bestRoute[1].DestinationPrefix } else { "N/A" }
                RouteMetric       = if ($bestRoute.Count -gt 1) { $bestRoute[1].RouteMetric } else { "N/A" }
            }

            Write-Host "  Best route via: $($routeInfo.BestRoute.InterfaceAlias)" -ForegroundColor Gray
            Write-Host "  Next hop: $($routeInfo.BestRoute.NextHop)" -ForegroundColor Gray
        }

        $allRoutes = Get-NetRoute -ErrorAction SilentlyContinue | Where-Object {
            $_.DestinationPrefix -ne "0.0.0.0/0" -and
            $_.NextHop -ne "0.0.0.0" -and
            $_.NextHop -ne "::"
        } | Select-Object -First 20

        foreach ($route in $allRoutes) {
            $routeInfo.Routes += @{
                DestinationPrefix = $route.DestinationPrefix
                NextHop           = $route.NextHop
                InterfaceAlias    = $route.InterfaceAlias
                RouteMetric       = $route.RouteMetric
                InterfaceMetric   = $route.InterfaceMetric
            }
        }
    }
    catch {
        Write-Host "  [ERROR] Failed to get routing info: $_" -ForegroundColor Red
        $routeInfo.Error = $_.Exception.Message
    }

    Write-Host "[Routing] Complete." -ForegroundColor Cyan
    return $routeInfo
}

Export-ModuleMember -Function Invoke-NetworkPathDiscovery, Get-NetworkInterfaceInfo, Get-RoutingInfo
