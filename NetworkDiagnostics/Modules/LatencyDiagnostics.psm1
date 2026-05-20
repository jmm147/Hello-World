function Invoke-LatencyDiagnostics {
    <#
    .SYNOPSIS
        Performs comprehensive latency and packet loss testing using ICMP ping.
        Tests against the destination and all intermediate hops.
    .PARAMETER DestinationIP
        The destination IP address.
    .PARAMETER PingCount
        Number of pings to send.
    .PARAMETER TimeoutMs
        Ping timeout in milliseconds.
    .PARAMETER PacketSize
        Ping packet size in bytes.
    .PARAMETER IntermediateHops
        Array of hop IP addresses from traceroute to also test.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$DestinationIP,

        [Parameter(Mandatory)]
        [int]$PingCount,

        [Parameter(Mandatory)]
        [int]$TimeoutMs,

        [Parameter(Mandatory)]
        [int]$PacketSize,

        [Parameter()]
        [array]$IntermediateHops = @()
    )

    Write-Host "[Latency] Starting latency and packet loss diagnostics..." -ForegroundColor Cyan

    $results = @{
        DestinationTest  = $null
        HopTests         = @()
        StartTime        = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        EndTime          = $null
    }

    # Test destination
    Write-Host "  Testing destination: $DestinationIP ($PingCount pings, ${PacketSize}B, ${TimeoutMs}ms timeout)..." -ForegroundColor Gray
    $results.DestinationTest = Invoke-PingTest -Target $DestinationIP -Count $PingCount -TimeoutMs $TimeoutMs -PacketSize $PacketSize -Label "Destination"

    # Test intermediate hops
    $validHops = $IntermediateHops | Where-Object { $_ -ne "*" -and $_ -ne "" -and $_ -ne $null }
    if ($validHops.Count -gt 0) {
        Write-Host "  Testing $($validHops.Count) intermediate hops..." -ForegroundColor Gray
        foreach ($hop in $validHops) {
            $hopTest = Invoke-PingTest -Target $hop -Count ([math]::Min($PingCount, 10)) -TimeoutMs $TimeoutMs -PacketSize $PacketSize -Label "Hop $hop"
            $results.HopTests += $hopTest
        }
    }

    $results.EndTime = Get-Date -Format "yyyy-MM-dd HH:mm:ss"

    Write-Host "[Latency] Complete." -ForegroundColor Cyan
    return $results
}

function Invoke-PingTest {
    <#
    .SYNOPSIS
        Performs a ping test and returns detailed statistics.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Target,

        [Parameter(Mandatory)]
        [int]$Count,

        [Parameter(Mandatory)]
        [int]$TimeoutMs,

        [Parameter(Mandatory)]
        [int]$PacketSize,

        [Parameter()]
        [string]$Label = ""
    )

    $pingResult = @{
        Target         = $Target
        Label          = $Label
        Count          = $Count
        PacketSize     = $PacketSize
        TimeoutMs      = $TimeoutMs
        Sent           = 0
        Received       = 0
        Lost           = 0
        PacketLossPercent = 0
        MinMs          = [double]::MaxValue
        MaxMs          = 0
        AvgMs          = 0
        JitterMs       = 0
        StdDevMs       = 0
        AllLatencies   = @()
        StatusCounts   = @{}
        Error          = $null
    }

    try {
        $latencies = @()
        $timeoutSec = [math]::Max([math]::Ceiling($TimeoutMs / 1000), 1)

        for ($i = 1; $i -le $Count; $i++) {
            $pingResult.Sent++

            try {
                $ping = Test-Connection -TargetName $Target -Count 1 -TimeoutSeconds $timeoutSec -BufferSize $PacketSize -ErrorAction Stop

                if ($ping) {
                    $latency = if ($ping.Latency -ne $null) { [double]$ping.Latency }
                               elseif ($ping.ResponseTime -ne $null) { [double]$ping.ResponseTime }
                               else { 0 }

                    $pingResult.Received++
                    $latencies += $latency
                    $pingResult.AllLatencies += $latency

                    $status = if ($ping.Status) { $ping.Status.ToString() } else { "Success" }
                    if (-not $pingResult.StatusCounts.ContainsKey($status)) {
                        $pingResult.StatusCounts[$status] = 0
                    }
                    $pingResult.StatusCounts[$status]++
                }
                else {
                    $pingResult.Lost++
                    $pingResult.AllLatencies += -1
                }
            }
            catch {
                $pingResult.Lost++
                $pingResult.AllLatencies += -1

                $errorStatus = "Failed"
                if (-not $pingResult.StatusCounts.ContainsKey($errorStatus)) {
                    $pingResult.StatusCounts[$errorStatus] = 0
                }
                $pingResult.StatusCounts[$errorStatus]++
            }

            if ($i % 50 -eq 0) {
                Write-Host "    $Label`: $i/$Count pings sent..." -ForegroundColor DarkGray
            }
        }

        $pingResult.PacketLossPercent = if ($pingResult.Sent -gt 0) {
            [math]::Round(($pingResult.Lost / $pingResult.Sent) * 100, 2)
        } else { 100 }

        if ($latencies.Count -gt 0) {
            $pingResult.MinMs = [math]::Round(($latencies | Measure-Object -Minimum).Minimum, 2)
            $pingResult.MaxMs = [math]::Round(($latencies | Measure-Object -Maximum).Maximum, 2)
            $pingResult.AvgMs = [math]::Round(($latencies | Measure-Object -Average).Average, 2)

            # Jitter (average of absolute differences between consecutive measurements)
            if ($latencies.Count -gt 1) {
                $diffs = @()
                for ($j = 1; $j -lt $latencies.Count; $j++) {
                    $diffs += [math]::Abs($latencies[$j] - $latencies[$j - 1])
                }
                $pingResult.JitterMs = [math]::Round(($diffs | Measure-Object -Average).Average, 2)

                # Standard deviation
                $mean = $pingResult.AvgMs
                $sumSquares = ($latencies | ForEach-Object { [math]::Pow($_ - $mean, 2) } | Measure-Object -Sum).Sum
                $pingResult.StdDevMs = [math]::Round([math]::Sqrt($sumSquares / $latencies.Count), 2)
            }
        }
        else {
            $pingResult.MinMs = -1
            $pingResult.MaxMs = -1
            $pingResult.AvgMs = -1
        }

        $lossColor = if ($pingResult.PacketLossPercent -eq 0) { "Green" }
                     elseif ($pingResult.PacketLossPercent -lt 5) { "Yellow" }
                     else { "Red" }

        Write-Host "    $Label`: Avg=$($pingResult.AvgMs)ms, Min=$($pingResult.MinMs)ms, Max=$($pingResult.MaxMs)ms, Jitter=$($pingResult.JitterMs)ms, Loss=$($pingResult.PacketLossPercent)%" -ForegroundColor $lossColor
    }
    catch {
        Write-Host "    $Label`: [ERROR] $_" -ForegroundColor Red
        $pingResult.Error = $_.Exception.Message
    }

    return $pingResult
}

Export-ModuleMember -Function Invoke-LatencyDiagnostics, Invoke-PingTest
