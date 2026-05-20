function Invoke-MTUDiagnostics {
    <#
    .SYNOPSIS
        Performs Path MTU Discovery to find the maximum transmission unit
        that can traverse the network path without fragmentation.
    .PARAMETER DestinationIP
        The destination IP address.
    .PARAMETER StartSize
        Starting MTU size to test (typically 1500).
    .PARAMETER EndSize
        Minimum MTU size to test (typically 576).
    .PARAMETER StepSize
        Decrement step for binary/linear search.
    .PARAMETER TimeoutMs
        Timeout per test in milliseconds.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$DestinationIP,

        [Parameter(Mandatory)]
        [int]$StartSize,

        [Parameter(Mandatory)]
        [int]$EndSize,

        [Parameter(Mandatory)]
        [int]$StepSize,

        [Parameter(Mandatory)]
        [int]$TimeoutMs
    )

    Write-Host "[MTU] Starting Path MTU Discovery to $DestinationIP..." -ForegroundColor Cyan
    Write-Host "  Range: $StartSize - $EndSize bytes, Step: $StepSize bytes" -ForegroundColor Gray

    $results = @{
        DestinationIP   = $DestinationIP
        StartSize       = $StartSize
        EndSize         = $EndSize
        StepSize        = $StepSize
        TimeoutMs       = $TimeoutMs
        PathMTU         = -1
        TestResults     = @()
        StartTime       = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        EndTime         = $null
        Error           = $null
    }

    try {
        $timeoutSec = [math]::Max([math]::Ceiling($TimeoutMs / 1000), 1)

        # IP header (20 bytes) + ICMP header (8 bytes) = 28 bytes overhead
        $headerOverhead = 28
        $lastSuccess = $EndSize
        $lastFail = $StartSize + 1

        # Linear search from top down
        $currentSize = $StartSize

        while ($currentSize -ge $EndSize) {
            $payloadSize = $currentSize - $headerOverhead

            if ($payloadSize -le 0) {
                $currentSize -= $StepSize
                continue
            }

            $testResult = @{
                MTUSize     = $currentSize
                PayloadSize = $payloadSize
                Success     = $false
                ResponseMs  = -1
            }

            try {
                $ping = Test-Connection -TargetName $DestinationIP -Count 1 -TimeoutSeconds $timeoutSec -BufferSize $payloadSize -DontFragment -ErrorAction Stop

                if ($ping) {
                    $testResult.Success = $true
                    $testResult.ResponseMs = if ($ping.Latency) { $ping.Latency }
                                             elseif ($ping.ResponseTime) { $ping.ResponseTime }
                                             else { 0 }

                    if ($currentSize -gt $lastSuccess) {
                        $lastSuccess = $currentSize
                    }

                    Write-Host "    MTU $currentSize`: OK ($($testResult.ResponseMs)ms)" -ForegroundColor Green
                }
                else {
                    Write-Host "    MTU $currentSize`: No response" -ForegroundColor Yellow
                }
            }
            catch {
                $testResult.Success = $false
                if ($currentSize -lt $lastFail) {
                    $lastFail = $currentSize
                }
                Write-Host "    MTU $currentSize`: Fragmentation needed or blocked" -ForegroundColor Yellow
            }

            $results.TestResults += $testResult
            $currentSize -= $StepSize
        }

        # Determine path MTU (largest successful size)
        $successfulTests = $results.TestResults | Where-Object { $_.Success } | Sort-Object MTUSize -Descending
        if ($successfulTests) {
            $results.PathMTU = $successfulTests[0].MTUSize

            # Refine with smaller steps if the gap is larger than the step size
            $topSuccess = $results.PathMTU
            $bottomFail = $lastFail

            if (($bottomFail - $topSuccess) -gt 1 -and $StepSize -gt 1) {
                Write-Host "  Refining MTU between $topSuccess and $bottomFail..." -ForegroundColor Gray
                $refineSize = $topSuccess + 1

                while ($refineSize -lt $bottomFail) {
                    $payloadSize = $refineSize - $headerOverhead
                    if ($payloadSize -le 0) {
                        $refineSize++
                        continue
                    }

                    $refineTest = @{
                        MTUSize     = $refineSize
                        PayloadSize = $payloadSize
                        Success     = $false
                        ResponseMs  = -1
                    }

                    try {
                        $ping = Test-Connection -TargetName $DestinationIP -Count 1 -TimeoutSeconds $timeoutSec -BufferSize $payloadSize -DontFragment -ErrorAction Stop

                        if ($ping) {
                            $refineTest.Success = $true
                            $refineTest.ResponseMs = if ($ping.Latency) { $ping.Latency } else { 0 }
                            $results.PathMTU = $refineSize
                            Write-Host "    Refine MTU $refineSize`: OK" -ForegroundColor Green
                        }
                    }
                    catch {
                        Write-Host "    Refine MTU $refineSize`: Blocked" -ForegroundColor DarkGray
                    }

                    $results.TestResults += $refineTest
                    $refineSize++
                }
            }
        }
        else {
            Write-Host "  [WARNING] No successful MTU test found." -ForegroundColor Red
            $results.PathMTU = -1
        }
    }
    catch {
        Write-Host "  [ERROR] MTU discovery failed: $_" -ForegroundColor Red
        $results.Error = $_.Exception.Message
    }

    $results.EndTime = Get-Date -Format "yyyy-MM-dd HH:mm:ss"

    if ($results.PathMTU -gt 0) {
        Write-Host "[MTU] Path MTU: $($results.PathMTU) bytes" -ForegroundColor Cyan
    }
    else {
        Write-Host "[MTU] Could not determine Path MTU." -ForegroundColor Yellow
    }

    return $results
}

Export-ModuleMember -Function Invoke-MTUDiagnostics
