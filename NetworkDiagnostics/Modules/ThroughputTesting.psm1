function Invoke-ThroughputTesting {
    <#
    .SYNOPSIS
        Performs throughput testing by transferring files between the source and a
        network share destination. Tests both single large zeroed files and batches
        of multiple small random files.
    .PARAMETER SharePath
        UNC path to the network share.
    .PARAMETER LocalTempPath
        Local temporary directory for generating test files.
    .PARAMETER LargeFileSizesGB
        Array of file sizes in GB for single-file transfer tests.
    .PARAMETER SmallFileBatches
        Array of batch configurations with FileCount, MinSizeKB, MaxSizeKB.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$SharePath,

        [Parameter(Mandatory)]
        [string]$LocalTempPath,

        [Parameter(Mandatory)]
        [array]$LargeFileSizesGB,

        [Parameter(Mandatory)]
        [array]$SmallFileBatches
    )

    Write-Host "[Throughput] Starting throughput testing..." -ForegroundColor Cyan
    Write-Host "  Share: $SharePath" -ForegroundColor Gray
    Write-Host "  Local temp: $LocalTempPath" -ForegroundColor Gray

    $results = @{
        SharePath           = $SharePath
        LocalTempPath       = $LocalTempPath
        LargeFileResults    = @()
        SmallFileResults    = @()
        StartTime           = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        EndTime             = $null
        ShareAccessible     = $false
        Error               = $null
    }

    # Ensure local temp directory exists
    try {
        if (-not (Test-Path $LocalTempPath)) {
            New-Item -Path $LocalTempPath -ItemType Directory -Force | Out-Null
            Write-Host "  Created local temp directory: $LocalTempPath" -ForegroundColor Gray
        }
    }
    catch {
        Write-Host "  [ERROR] Cannot create local temp directory: $_" -ForegroundColor Red
        $results.Error = "Cannot create local temp directory: $($_.Exception.Message)"
        return $results
    }

    # Test share accessibility
    try {
        if (Test-Path $SharePath) {
            $results.ShareAccessible = $true
            Write-Host "  Share is accessible." -ForegroundColor Green
        }
        else {
            Write-Host "  [ERROR] Share path is not accessible: $SharePath" -ForegroundColor Red
            $results.Error = "Share path not accessible"
            $results.ShareAccessible = $false
            return $results
        }
    }
    catch {
        Write-Host "  [ERROR] Cannot test share accessibility: $_" -ForegroundColor Red
        $results.Error = "Cannot test share: $($_.Exception.Message)"
        return $results
    }

    $remoteTestDir = Join-Path $SharePath "NetworkDiagTest_$(Get-Date -Format 'yyyyMMdd_HHmmss')"

    try {
        New-Item -Path $remoteTestDir -ItemType Directory -Force | Out-Null
        Write-Host "  Created remote test directory: $remoteTestDir" -ForegroundColor Gray
    }
    catch {
        Write-Host "  [ERROR] Cannot create test directory on share: $_" -ForegroundColor Red
        $results.Error = "Cannot create directory on share: $($_.Exception.Message)"
        return $results
    }

    # --- Large File (Zeroed) Transfer Tests ---
    Write-Host ""
    Write-Host "  --- Single Large File Tests (Zeroed Files) ---" -ForegroundColor Yellow

    foreach ($sizeGB in $LargeFileSizesGB) {
        Write-Host ""
        Write-Host "  Testing ${sizeGB}GB zeroed file transfer..." -ForegroundColor Cyan

        $fileResult = @{
            FileSizeGB          = $sizeGB
            FileSizeBytes       = [long]($sizeGB * 1073741824)
            FileType            = "Zeroed"
            WriteSpeedMBps      = -1
            ReadSpeedMBps       = -1
            WriteTimeSeconds    = -1
            ReadTimeSeconds     = -1
            WriteThroughputGbps = -1
            ReadThroughputGbps  = -1
            Error               = $null
        }

        $localFile = Join-Path $LocalTempPath "testfile_${sizeGB}GB.dat"
        $remoteFile = Join-Path $remoteTestDir "testfile_${sizeGB}GB.dat"

        try {
            # Create zeroed file locally
            Write-Host "    Creating ${sizeGB}GB zeroed file locally..." -ForegroundColor Gray
            $createStopwatch = [System.Diagnostics.Stopwatch]::StartNew()

            $fileStream = [System.IO.File]::Create($localFile)
            $bufferSize = 1048576  # 1MB buffer
            $buffer = New-Object byte[] $bufferSize
            $totalBytes = $fileResult.FileSizeBytes
            $bytesWritten = 0

            while ($bytesWritten -lt $totalBytes) {
                $writeSize = [math]::Min($bufferSize, $totalBytes - $bytesWritten)
                $fileStream.Write($buffer, 0, $writeSize)
                $bytesWritten += $writeSize
            }

            $fileStream.Flush()
            $fileStream.Close()
            $fileStream.Dispose()
            $createStopwatch.Stop()

            Write-Host "    Local file created in $([math]::Round($createStopwatch.Elapsed.TotalSeconds, 2))s" -ForegroundColor DarkGray

            # Write test (local -> remote)
            Write-Host "    Writing to network share..." -ForegroundColor Gray
            $writeStopwatch = [System.Diagnostics.Stopwatch]::StartNew()
            Copy-Item -Path $localFile -Destination $remoteFile -Force
            $writeStopwatch.Stop()

            $fileResult.WriteTimeSeconds = [math]::Round($writeStopwatch.Elapsed.TotalSeconds, 2)
            $fileResult.WriteSpeedMBps = [math]::Round(($fileResult.FileSizeBytes / 1048576) / $writeStopwatch.Elapsed.TotalSeconds, 2)
            $fileResult.WriteThroughputGbps = [math]::Round(($fileResult.FileSizeBytes * 8 / 1000000000) / $writeStopwatch.Elapsed.TotalSeconds, 4)

            Write-Host "    Write: $($fileResult.WriteSpeedMBps) MB/s ($($fileResult.WriteThroughputGbps) Gbps) in $($fileResult.WriteTimeSeconds)s" -ForegroundColor Green

            # Remove local file before read test
            Remove-Item -Path $localFile -Force -ErrorAction SilentlyContinue

            # Read test (remote -> local)
            Write-Host "    Reading from network share..." -ForegroundColor Gray
            $readStopwatch = [System.Diagnostics.Stopwatch]::StartNew()
            Copy-Item -Path $remoteFile -Destination $localFile -Force
            $readStopwatch.Stop()

            $fileResult.ReadTimeSeconds = [math]::Round($readStopwatch.Elapsed.TotalSeconds, 2)
            $fileResult.ReadSpeedMBps = [math]::Round(($fileResult.FileSizeBytes / 1048576) / $readStopwatch.Elapsed.TotalSeconds, 2)
            $fileResult.ReadThroughputGbps = [math]::Round(($fileResult.FileSizeBytes * 8 / 1000000000) / $readStopwatch.Elapsed.TotalSeconds, 4)

            Write-Host "    Read: $($fileResult.ReadSpeedMBps) MB/s ($($fileResult.ReadThroughputGbps) Gbps) in $($fileResult.ReadTimeSeconds)s" -ForegroundColor Green
        }
        catch {
            $fileResult.Error = $_.Exception.Message
            Write-Host "    [ERROR] Large file test failed: $_" -ForegroundColor Red
        }
        finally {
            # Cleanup
            Remove-Item -Path $localFile -Force -ErrorAction SilentlyContinue
            Remove-Item -Path $remoteFile -Force -ErrorAction SilentlyContinue
        }

        $results.LargeFileResults += $fileResult
    }

    # --- Small File Batch Transfer Tests ---
    Write-Host ""
    Write-Host "  --- Multiple Small File Tests (Random Data) ---" -ForegroundColor Yellow

    foreach ($batch in $SmallFileBatches) {
        $fileCount = $batch.FileCount
        $minSizeKB = $batch.MinSizeKB
        $maxSizeKB = $batch.MaxSizeKB

        Write-Host ""
        Write-Host "  Testing batch: $fileCount files (${minSizeKB}KB - ${maxSizeKB}KB)..." -ForegroundColor Cyan

        $batchResult = @{
            FileCount           = $fileCount
            MinSizeKB           = $minSizeKB
            MaxSizeKB           = $maxSizeKB
            TotalSizeBytes      = 0
            WriteSpeedMBps      = -1
            ReadSpeedMBps       = -1
            WriteTimeSeconds    = -1
            ReadTimeSeconds     = -1
            WriteIOPS           = -1
            ReadIOPS            = -1
            AvgFileSizeKB       = 0
            Error               = $null
        }

        $localBatchDir = Join-Path $LocalTempPath "batch_${fileCount}_files"
        $remoteBatchDir = Join-Path $remoteTestDir "batch_${fileCount}_files"

        try {
            # Create local batch directory
            New-Item -Path $localBatchDir -ItemType Directory -Force | Out-Null

            # Generate random files
            Write-Host "    Generating $fileCount random files..." -ForegroundColor Gray
            $random = New-Object System.Random
            $totalSize = 0
            $genStopwatch = [System.Diagnostics.Stopwatch]::StartNew()

            for ($i = 1; $i -le $fileCount; $i++) {
                $fileSizeKB = $random.Next($minSizeKB, $maxSizeKB + 1)
                $fileSizeBytes = $fileSizeKB * 1024
                $totalSize += $fileSizeBytes

                $fileData = New-Object byte[] $fileSizeBytes
                $random.NextBytes($fileData)

                $fileName = "file_$($i.ToString('D6')).dat"
                [System.IO.File]::WriteAllBytes((Join-Path $localBatchDir $fileName), $fileData)

                if ($i % 10000 -eq 0) {
                    Write-Host "      Generated $i/$fileCount files..." -ForegroundColor DarkGray
                }
            }

            $genStopwatch.Stop()
            $batchResult.TotalSizeBytes = $totalSize
            $batchResult.AvgFileSizeKB = [math]::Round($totalSize / $fileCount / 1024, 2)

            Write-Host "    Generated $fileCount files ($([math]::Round($totalSize / 1048576, 2)) MB total) in $([math]::Round($genStopwatch.Elapsed.TotalSeconds, 2))s" -ForegroundColor DarkGray

            # Write test (local -> remote)
            Write-Host "    Writing $fileCount files to network share..." -ForegroundColor Gray
            New-Item -Path $remoteBatchDir -ItemType Directory -Force | Out-Null

            $writeStopwatch = [System.Diagnostics.Stopwatch]::StartNew()
            Copy-Item -Path "$localBatchDir\*" -Destination $remoteBatchDir -Force -Recurse
            $writeStopwatch.Stop()

            $batchResult.WriteTimeSeconds = [math]::Round($writeStopwatch.Elapsed.TotalSeconds, 2)
            $batchResult.WriteSpeedMBps = [math]::Round(($totalSize / 1048576) / $writeStopwatch.Elapsed.TotalSeconds, 2)
            $batchResult.WriteIOPS = [math]::Round($fileCount / $writeStopwatch.Elapsed.TotalSeconds, 0)

            Write-Host "    Write: $($batchResult.WriteSpeedMBps) MB/s, $($batchResult.WriteIOPS) IOPS in $($batchResult.WriteTimeSeconds)s" -ForegroundColor Green

            # Cleanup local before read test
            Remove-Item -Path $localBatchDir -Recurse -Force -ErrorAction SilentlyContinue
            New-Item -Path $localBatchDir -ItemType Directory -Force | Out-Null

            # Read test (remote -> local)
            Write-Host "    Reading $fileCount files from network share..." -ForegroundColor Gray
            $readStopwatch = [System.Diagnostics.Stopwatch]::StartNew()
            Copy-Item -Path "$remoteBatchDir\*" -Destination $localBatchDir -Force -Recurse
            $readStopwatch.Stop()

            $batchResult.ReadTimeSeconds = [math]::Round($readStopwatch.Elapsed.TotalSeconds, 2)
            $batchResult.ReadSpeedMBps = [math]::Round(($totalSize / 1048576) / $readStopwatch.Elapsed.TotalSeconds, 2)
            $batchResult.ReadIOPS = [math]::Round($fileCount / $readStopwatch.Elapsed.TotalSeconds, 0)

            Write-Host "    Read: $($batchResult.ReadSpeedMBps) MB/s, $($batchResult.ReadIOPS) IOPS in $($batchResult.ReadTimeSeconds)s" -ForegroundColor Green
        }
        catch {
            $batchResult.Error = $_.Exception.Message
            Write-Host "    [ERROR] Batch test failed: $_" -ForegroundColor Red
        }
        finally {
            # Cleanup
            Remove-Item -Path $localBatchDir -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -Path $remoteBatchDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        $results.SmallFileResults += $batchResult
    }

    # Cleanup remote test directory
    try {
        Remove-Item -Path $remoteTestDir -Recurse -Force -ErrorAction SilentlyContinue
        Write-Host "  Cleaned up remote test directory." -ForegroundColor Gray
    }
    catch {
        Write-Host "  [WARNING] Could not clean up remote test directory." -ForegroundColor Yellow
    }

    $results.EndTime = Get-Date -Format "yyyy-MM-dd HH:mm:ss"

    Write-Host "[Throughput] Complete." -ForegroundColor Cyan
    return $results
}

Export-ModuleMember -Function Invoke-ThroughputTesting
