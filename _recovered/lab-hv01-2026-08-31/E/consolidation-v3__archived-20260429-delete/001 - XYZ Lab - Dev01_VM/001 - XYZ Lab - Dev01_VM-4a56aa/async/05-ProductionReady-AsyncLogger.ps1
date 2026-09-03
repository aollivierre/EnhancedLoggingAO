# Production-Ready Async Logger Class
# Best practices implementation with queue-based batching

class AsyncLogger {
    [System.Collections.Concurrent.ConcurrentQueue[hashtable]]$Queue
    [System.Management.Automation.PowerShell]$Writer
    [System.IAsyncResult]$WriterHandle
    [string]$LogPath
    [int]$BatchSize = 25
    [int]$FlushIntervalMs = 500
    [bool]$IncludeThreadId = $true

    AsyncLogger([string]$logPath) {
        $this.LogPath = $logPath
        $this.Queue = [System.Collections.Concurrent.ConcurrentQueue[hashtable]]::new()
        $this.StartWriter()
    }

    [void] StartWriter() {
        $this.Writer = [PowerShell]::Create()

        $null = $this.Writer.AddScript({
            param($queue, $logPath, $batchSize, $flushInterval)

            $batch = New-Object System.Collections.Generic.List[string]
            $lastFlush = Get-Date

            while ($true) {
                $entry = $null

                if ($queue.TryDequeue([ref]$entry)) {
                    if ($entry.Message -eq "###STOP###") {
                        # Flush remaining batch and exit
                        if ($batch.Count -gt 0) {
                            Add-Content -Path $logPath -Value $batch -ErrorAction SilentlyContinue
                        }
                        break
                    }

                    # Format log entry
                    $logLine = "$($entry.Timestamp) | [$($entry.Level.PadRight(7))] | TID:$($entry.ThreadId.ToString().PadLeft(4)) | $($entry.Message)"

                    if ($entry.Data) {
                        $logLine += " | Data: $($entry.Data | ConvertTo-Json -Compress)"
                    }

                    $batch.Add($logLine)

                    # Write batch if full
                    if ($batch.Count -ge $batchSize) {
                        Add-Content -Path $logPath -Value $batch -ErrorAction SilentlyContinue
                        $batch.Clear()
                        $lastFlush = Get-Date
                    }
                }
                elseif ($batch.Count -gt 0 -and ((Get-Date) - $lastFlush).TotalMilliseconds -gt $flushInterval) {
                    # Flush based on time
                    Add-Content -Path $logPath -Value $batch -ErrorAction SilentlyContinue
                    $batch.Clear()
                    $lastFlush = Get-Date
                }
                else {
                    # Prevent CPU spinning
                    Start-Sleep -Milliseconds 20
                }
            }
        }).AddArgument($this.Queue).AddArgument($this.LogPath).AddArgument($this.BatchSize).AddArgument($this.FlushIntervalMs)

        $this.WriterHandle = $this.Writer.BeginInvoke()
    }

    [void] Log([string]$level, [string]$message, [object]$data) {
        $entry = @{
            Timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"
            Level = $level.ToUpper()
            Message = $message
            ThreadId = [System.Threading.Thread]::CurrentThread.ManagedThreadId
            Data = $data
        }

        $this.Queue.Enqueue($entry)
    }

    [void] Debug([string]$message) { $this.Log("DEBUG", $message, $null) }
    [void] Debug([string]$message, [object]$data) { $this.Log("DEBUG", $message, $data) }

    [void] Info([string]$message) { $this.Log("INFO", $message, $null) }
    [void] Info([string]$message, [object]$data) { $this.Log("INFO", $message, $data) }

    [void] Warning([string]$message) { $this.Log("WARNING", $message, $null) }
    [void] Warning([string]$message, [object]$data) { $this.Log("WARNING", $message, $data) }

    [void] Error([string]$message) { $this.Log("ERROR", $message, $null) }
    [void] Error([string]$message, [object]$data) { $this.Log("ERROR", $message, $data) }

    [void] Critical([string]$message) {
        # Critical logs are written synchronously to ensure capture
        $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"
        $tid = [System.Threading.Thread]::CurrentThread.ManagedThreadId
        $logLine = "$timestamp | [CRITICAL] | TID:$($tid.ToString().PadLeft(4)) | $message"
        Add-Content -Path $this.LogPath -Value $logLine -ErrorAction SilentlyContinue

        # Also add to async queue for consistency
        $this.Log("CRITICAL", $message, $null)
    }

    [void] Flush() {
        # Wait for queue to empty
        $timeout = [DateTime]::Now.AddSeconds(5)
        while ($this.Queue.Count -gt 0 -and [DateTime]::Now -lt $timeout) {
            Start-Sleep -Milliseconds 100
        }
    }

    [void] Dispose() {
        # Signal writer to stop
        $this.Queue.Enqueue(@{Message = "###STOP###"})

        # Wait for writer to finish
        if ($this.Writer -and $this.WriterHandle) {
            $null = $this.Writer.EndInvoke($this.WriterHandle)
            $this.Writer.Dispose()
        }
    }

    [int] GetQueueDepth() {
        return $this.Queue.Count
    }
}

# ============================================
# DEMO USAGE
# ============================================

Write-Host "`nProduction-Ready Async Logger Demo" -ForegroundColor Cyan
Write-Host "===================================" -ForegroundColor Cyan

# Initialize logger
$logger = [AsyncLogger]::new("C:\code\async\production.log")

try {
    Write-Host "`nSimulating application workflow..." -ForegroundColor Yellow

    # Application startup
    $logger.Info("Application starting", @{Version = "1.0.0"; Environment = "Production"})

    # Simulate various operations
    for ($i = 1; $i -le 50; $i++) {
        # Different log levels
        switch ($i % 5) {
            0 { $logger.Debug("Processing item $i") }
            1 { $logger.Info("Item $i processed successfully") }
            2 { $logger.Warning("Item $i required retry", @{RetryCount = 2}) }
            3 { $logger.Error("Failed to process item $i", @{ErrorCode = "ERR_$i"}) }
            4 { $logger.Info("Item $i cached", @{CacheKey = "item_$i"; TTL = 300}) }
        }

        # Simulate work
        Start-Sleep -Milliseconds 20

        # Show progress
        if ($i % 10 -eq 0) {
            Write-Host "  Processed $i items (Queue depth: $($logger.GetQueueDepth()))" -ForegroundColor Gray
        }
    }

    # Critical event (synchronous)
    Write-Host "`nSimulating critical event..." -ForegroundColor Red
    $logger.Critical("SYSTEM CRITICAL: Database connection lost!")

    # More processing
    $logger.Info("Attempting recovery...")
    Start-Sleep -Milliseconds 100
    $logger.Info("Recovery successful", @{RecoveryTime = "100ms"})

    # Application shutdown
    $logger.Info("Application shutting down gracefully")

    # Ensure all logs are written
    Write-Host "`nFlushing logs..." -ForegroundColor Yellow
    $logger.Flush()
}
finally {
    # Clean up
    $logger.Dispose()
    Write-Host "Logger disposed" -ForegroundColor Green
}

# Display results
Write-Host "`nLog file sample (last 20 lines):" -ForegroundColor Cyan
Get-Content "C:\code\async\production.log" -Tail 20

Write-Host "`nLog statistics:" -ForegroundColor Cyan
$logContent = Get-Content "C:\code\async\production.log"
$stats = $logContent | ForEach-Object {
    if ($_ -match '\[([A-Z]+)\s*\]') { $matches[1] }
} | Group-Object | Select-Object Name, Count

$stats | Format-Table -AutoSize

Write-Host "`nTotal log entries: $($logContent.Count)" -ForegroundColor Green