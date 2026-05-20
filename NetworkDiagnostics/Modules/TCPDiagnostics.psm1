function Invoke-TCPDiagnostics {
    <#
    .SYNOPSIS
        Tests TCP connectivity to specified ports on the destination, measuring
        connection establishment time and determining port accessibility.
    .PARAMETER DestinationIP
        The destination IP address.
    .PARAMETER Ports
        Array of port objects with Port and ServiceName properties.
    .PARAMETER TimeoutMs
        TCP connection timeout in milliseconds.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$DestinationIP,

        [Parameter(Mandatory)]
        [array]$Ports,

        [Parameter(Mandatory)]
        [int]$TimeoutMs
    )

    Write-Host "[TCP] Starting TCP connectivity diagnostics to $DestinationIP..." -ForegroundColor Cyan

    $results = @{
        DestinationIP   = $DestinationIP
        TimeoutMs       = $TimeoutMs
        PortResults     = @()
        StartTime       = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        EndTime         = $null
        Summary         = @{}
    }

    foreach ($portObj in $Ports) {
        $port = $portObj.Port
        $serviceName = $portObj.ServiceName

        Write-Host "  Testing port $port ($serviceName)..." -ForegroundColor Gray

        $portResult = @{
            Port            = $port
            ServiceName     = $serviceName
            IsOpen          = $false
            ConnectionMs    = -1
            TLSInfo         = $null
            Error           = $null
            BannerGrab      = $null
        }

        # TCP connection test
        try {
            $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

            $tcpClient = New-Object System.Net.Sockets.TcpClient
            $connectTask = $tcpClient.ConnectAsync($DestinationIP, $port)
            $completed = $connectTask.Wait($TimeoutMs)

            $stopwatch.Stop()

            if ($completed -and $tcpClient.Connected) {
                $portResult.IsOpen = $true
                $portResult.ConnectionMs = $stopwatch.ElapsedMilliseconds

                # Attempt banner grab on text-based protocols
                try {
                    $stream = $tcpClient.GetStream()
                    $stream.ReadTimeout = 2000

                    # For SSL/TLS ports, attempt TLS handshake
                    if ($port -in @(443, 636, 993, 995, 3389, 8443)) {
                        try {
                            $sslStream = New-Object System.Net.Security.SslStream($stream, $false, ({$true}))
                            $sslStopwatch = [System.Diagnostics.Stopwatch]::StartNew()
                            $sslStream.AuthenticateAsClient($DestinationIP)
                            $sslStopwatch.Stop()

                            $portResult.TLSInfo = @{
                                Protocol        = $sslStream.SslProtocol.ToString()
                                CipherAlgorithm = $sslStream.CipherAlgorithm.ToString()
                                CipherStrength  = $sslStream.CipherStrength
                                HashAlgorithm   = $sslStream.HashAlgorithm.ToString()
                                HandshakeMs     = $sslStopwatch.ElapsedMilliseconds
                                CertSubject     = if ($sslStream.RemoteCertificate) { $sslStream.RemoteCertificate.Subject } else { "N/A" }
                                CertExpiry      = if ($sslStream.RemoteCertificate) { $sslStream.RemoteCertificate.GetExpirationDateString() } else { "N/A" }
                            }

                            Write-Host "    TLS: $($portResult.TLSInfo.Protocol), Cipher: $($portResult.TLSInfo.CipherAlgorithm)/$($portResult.TLSInfo.CipherStrength)bit, Handshake: $($portResult.TLSInfo.HandshakeMs)ms" -ForegroundColor DarkGray

                            $sslStream.Dispose()
                        }
                        catch {
                            $portResult.TLSInfo = @{ Error = $_.Exception.Message }
                        }
                    }
                    else {
                        # Non-TLS banner grab
                        try {
                            $buffer = New-Object byte[] 1024
                            if ($stream.DataAvailable) {
                                $bytesRead = $stream.Read($buffer, 0, $buffer.Length)
                                if ($bytesRead -gt 0) {
                                    $portResult.BannerGrab = [System.Text.Encoding]::ASCII.GetString($buffer, 0, $bytesRead).Trim()
                                }
                            }
                        }
                        catch {
                            # Banner grab is best-effort
                        }
                    }
                }
                catch {
                    # Stream operations are best-effort
                }

                $tcpClient.Close()
                Write-Host "    Port $port`: OPEN ($($portResult.ConnectionMs)ms)" -ForegroundColor Green
            }
            else {
                $portResult.IsOpen = $false
                $portResult.Error = "Connection timed out"
                Write-Host "    Port $port`: CLOSED/FILTERED (timeout)" -ForegroundColor Red
            }
        }
        catch {
            $portResult.IsOpen = $false
            $portResult.Error = $_.Exception.InnerException.Message
            if (-not $portResult.Error) { $portResult.Error = $_.Exception.Message }

            if ($portResult.Error -match "refused") {
                Write-Host "    Port $port`: CLOSED (connection refused)" -ForegroundColor Red
            }
            else {
                Write-Host "    Port $port`: FILTERED/ERROR ($($portResult.Error))" -ForegroundColor Red
            }
        }
        finally {
            if ($tcpClient) {
                $tcpClient.Dispose()
            }
        }

        $results.PortResults += $portResult
    }

    # Summary
    $openPorts = ($results.PortResults | Where-Object { $_.IsOpen }).Count
    $closedPorts = ($results.PortResults | Where-Object { -not $_.IsOpen }).Count

    $results.Summary = @{
        TotalPorts  = $results.PortResults.Count
        OpenPorts   = $openPorts
        ClosedPorts = $closedPorts
        AvgConnectionMs = if ($openPorts -gt 0) {
            [math]::Round(($results.PortResults | Where-Object { $_.IsOpen } | Measure-Object -Property ConnectionMs -Average).Average, 2)
        } else { -1 }
    }

    $results.EndTime = Get-Date -Format "yyyy-MM-dd HH:mm:ss"

    Write-Host "[TCP] Complete. $openPorts open, $closedPorts closed/filtered." -ForegroundColor Cyan
    return $results
}

Export-ModuleMember -Function Invoke-TCPDiagnostics
