function Invoke-DNSDiagnostics {
    <#
    .SYNOPSIS
        Performs comprehensive DNS diagnostics including forward/reverse lookups
        and response time measurements across multiple DNS servers.
    .PARAMETER DNSServers
        Array of DNS server objects with IP and Name properties.
    .PARAMETER LookupNames
        Array of hostnames/FQDNs to resolve.
    .PARAMETER DestinationIP
        Destination IP for reverse lookup testing.
    .PARAMETER SourceIP
        Source IP for reverse lookup testing.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [array]$DNSServers,

        [Parameter(Mandatory)]
        [array]$LookupNames,

        [Parameter(Mandatory)]
        [string]$DestinationIP,

        [Parameter(Mandatory)]
        [string]$SourceIP
    )

    Write-Host "[DNS] Starting DNS diagnostics..." -ForegroundColor Cyan

    $results = @{
        ForwardLookups  = @()
        ReverseLookups  = @()
        ServerResults   = @()
        StartTime       = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        EndTime         = $null
        Summary         = @{}
    }

    # Forward lookups against each DNS server
    foreach ($dnsServer in $DNSServers) {
        Write-Host "  Testing DNS Server: $($dnsServer.Name) ($($dnsServer.IP))..." -ForegroundColor Gray

        $serverResult = @{
            ServerName      = $dnsServer.Name
            ServerIP        = $dnsServer.IP
            Reachable       = $false
            AverageMs       = 0
            Lookups         = @()
        }

        # Test DNS server reachability
        try {
            $pingResult = Test-Connection -TargetName $dnsServer.IP -Count 1 -TimeoutSeconds 5 -ErrorAction SilentlyContinue
            $serverResult.Reachable = ($null -ne $pingResult)
        }
        catch {
            $serverResult.Reachable = $false
        }

        $totalMs = 0
        $lookupCount = 0

        foreach ($name in $LookupNames) {
            $lookup = @{
                QueryName   = $name
                ServerIP    = $dnsServer.IP
                ServerName  = $dnsServer.Name
                RecordType  = "A"
                Result      = @()
                ResponseMs  = -1
                Success     = $false
                Error       = $null
            }

            try {
                $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
                $dnsResult = Resolve-DnsName -Name $name -Server $dnsServer.IP -Type A -DnsOnly -ErrorAction Stop
                $stopwatch.Stop()

                $lookup.ResponseMs = $stopwatch.ElapsedMilliseconds
                $lookup.Success = $true

                foreach ($record in $dnsResult) {
                    if ($record.Type -eq 'A') {
                        $lookup.Result += $record.IPAddress
                    }
                    elseif ($record.Type -eq 'CNAME') {
                        $lookup.Result += "CNAME: $($record.NameHost)"
                    }
                }

                $totalMs += $lookup.ResponseMs
                $lookupCount++

                Write-Host "    Forward: $name -> $($lookup.Result -join ', ') (${($lookup.ResponseMs)}ms)" -ForegroundColor Gray
            }
            catch {
                $lookup.Error = $_.Exception.Message
                Write-Host "    Forward: $name -> FAILED ($($_.Exception.Message))" -ForegroundColor Red
            }

            $results.ForwardLookups += $lookup
            $serverResult.Lookups += $lookup
        }

        $serverResult.AverageMs = if ($lookupCount -gt 0) { [math]::Round($totalMs / $lookupCount, 2) } else { -1 }
        $results.ServerResults += $serverResult
    }

    # Reverse lookups
    Write-Host "  Performing reverse lookups..." -ForegroundColor Gray
    $reverseIPs = @($DestinationIP, $SourceIP)

    foreach ($dnsServer in $DNSServers) {
        foreach ($ip in $reverseIPs) {
            $reverseLookup = @{
                IPAddress   = $ip
                ServerIP    = $dnsServer.IP
                ServerName  = $dnsServer.Name
                Hostname    = $null
                ResponseMs  = -1
                Success     = $false
                Error       = $null
            }

            try {
                $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
                $reverseResult = Resolve-DnsName -Name $ip -Server $dnsServer.IP -Type PTR -DnsOnly -ErrorAction Stop
                $stopwatch.Stop()

                $reverseLookup.ResponseMs = $stopwatch.ElapsedMilliseconds
                $reverseLookup.Hostname = ($reverseResult | Where-Object { $_.Type -eq 'PTR' } | Select-Object -First 1).NameHost
                $reverseLookup.Success = $true

                Write-Host "    Reverse: $ip -> $($reverseLookup.Hostname) (${($reverseLookup.ResponseMs)}ms) via $($dnsServer.Name)" -ForegroundColor Gray
            }
            catch {
                $reverseLookup.Error = $_.Exception.Message
                Write-Host "    Reverse: $ip -> FAILED via $($dnsServer.Name) ($($_.Exception.Message))" -ForegroundColor Yellow
            }

            $results.ReverseLookups += $reverseLookup
        }
    }

    # Summary
    $totalForward = $results.ForwardLookups.Count
    $successForward = ($results.ForwardLookups | Where-Object { $_.Success }).Count
    $totalReverse = $results.ReverseLookups.Count
    $successReverse = ($results.ReverseLookups | Where-Object { $_.Success }).Count

    $results.Summary = @{
        TotalForwardLookups     = $totalForward
        SuccessfulForward       = $successForward
        FailedForward           = $totalForward - $successForward
        TotalReverseLookups     = $totalReverse
        SuccessfulReverse       = $successReverse
        FailedReverse           = $totalReverse - $successReverse
        FastestServer           = ($results.ServerResults | Where-Object { $_.AverageMs -gt 0 } | Sort-Object AverageMs | Select-Object -First 1).ServerName
        SlowestServer           = ($results.ServerResults | Where-Object { $_.AverageMs -gt 0 } | Sort-Object AverageMs -Descending | Select-Object -First 1).ServerName
    }

    $results.EndTime = Get-Date -Format "yyyy-MM-dd HH:mm:ss"

    Write-Host "[DNS] Complete. Forward: $successForward/$totalForward succeeded, Reverse: $successReverse/$totalReverse succeeded." -ForegroundColor Cyan
    return $results
}

Export-ModuleMember -Function Invoke-DNSDiagnostics
