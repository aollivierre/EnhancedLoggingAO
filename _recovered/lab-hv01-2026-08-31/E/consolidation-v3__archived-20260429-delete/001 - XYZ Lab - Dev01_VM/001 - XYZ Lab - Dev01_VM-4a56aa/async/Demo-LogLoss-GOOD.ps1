# DEMO: PROPER ASYNC LOGGING - How to prevent log loss
# Shows correct error handling and cleanup

Write-Host "`n===========================================" -ForegroundColor Green
Write-Host "  PROPER ASYNC LOGGING (GOOD EXAMPLE)" -ForegroundColor Green
Write-Host "===========================================" -ForegroundColor Green

$LogFile = "C:\code\async\logloss-good.log"
Remove-Item $LogFile -Force -ErrorAction SilentlyContinue

# Setup async logger with proper management
Add-Type -AssemblyName System.Collections.Concurrent
$LogQueue = [System.Collections.Concurrent.ConcurrentQueue[string]]::new()

$Writer = [PowerShell]::Create()
$null = $Writer.AddScript({
    param($queue, $logPath)

    $batch = @()
    while ($true) {
        $msg = $null
        if ($queue.TryDequeue([ref]$msg)) {
            if ($msg -eq "STOP") {
                if ($batch.Count -gt 0) {
                    Add-Content -Path $logPath -Value $batch
                }
                break
            }

            # Check for critical messages
            if ($msg -like "*CRITICAL:*" -or $msg -like "*FATAL:*") {
                # Write critical messages immediately
                Add-Content -Path $logPath -Value $msg
            } else {
                $batch += $msg

                # Batch write every 20 messages
                if ($batch.Count -ge 20) {
                    Start-Sleep -Milliseconds 300  # Simulate slow disk I/O
                    Add-Content -Path $logPath -Value $batch
                    $batch = @()
                }
            }
        } else {
            # Flush partial batch after timeout
            if ($batch.Count -gt 0) {
                Add-Content -Path $logPath -Value $batch
                $batch = @()
            }
            Start-Sleep -Milliseconds 100
        }
    }
}).AddArgument($LogQueue).AddArgument($LogFile)

$AsyncHandle = $Writer.BeginInvoke()

function Write-Log {
    param(
        [string]$Message,
        [switch]$Critical
    )

    $timestamp = Get-Date -Format "HH:mm:ss.fff"
    $prefix = if ($Critical) { "CRITICAL: " } else { "" }
    $logEntry = "$timestamp | $prefix$Message"

    if ($Critical) {
        # Critical logs written synchronously AND queued
        Add-Content -Path $LogFile -Value $logEntry
    }

    $LogQueue.Enqueue($logEntry)
}

function Dispose-Logger {
    Write-Host "  Flushing log queue ($($LogQueue.Count) pending)..." -ForegroundColor Yellow

    # Signal stop and wait
    $LogQueue.Enqueue("STOP")
    $null = $Writer.EndInvoke($AsyncHandle)
    $Writer.Dispose()

    Write-Host "  All logs flushed successfully!" -ForegroundColor Green
}

# SIMULATE THE SAME SCRIPT BUT WITH PROPER HANDLING
try {
    Write-Host "`nSimulating a script with proper error handling..." -ForegroundColor Yellow

    # Important startup logs
    Write-Log "APPLICATION STARTED"
    Write-Log "Configuration loaded"
    Write-Log "Database connected"

    # Process some items
    Write-Host "Processing items..." -ForegroundColor Yellow
    for ($i = 1; $i -le 50; $i++) {
        Write-Log "Processing item #$i"

        # Simulate the same error condition
        if ($i -eq 35) {
            Write-Log "ERROR: Critical failure at item #35!" -Critical
            Write-Log "Stack trace: System.Exception at line 35"
            Write-Log "Attempting recovery..."
            Write-Log "Recovery failed!"
            Write-Log "FATAL: Application must terminate" -Critical

            Write-Host "`nERROR OCCURRED! Handling gracefully..." -ForegroundColor Yellow
            Write-Host "Queue has $($LogQueue.Count) logs pending..." -ForegroundColor Yellow

            # Properly throw to trigger cleanup
            throw "Critical failure at item #35"
        }
    }

    Write-Log "All items processed successfully"
}
catch {
    Write-Host "`n[ERROR HANDLER]" -ForegroundColor Yellow
    Write-Host "Caught error: $_" -ForegroundColor Red

    # Log the error
    Write-Log "EXCEPTION: $_" -Critical
    Write-Log "Script terminating due to unhandled exception" -Critical
}
finally {
    Write-Host "`n[CLEANUP BLOCK - ALWAYS RUNS]" -ForegroundColor Green
    Write-Host "Ensuring all logs are written..." -ForegroundColor Yellow

    # CRITICAL: Always dispose the logger
    Dispose-Logger

    Write-Host "`n[VERIFICATION]" -ForegroundColor Cyan
    $written = if (Test-Path $LogFile) { (Get-Content $LogFile).Count } else { 0 }
    Write-Host "  Total logs written: $written" -ForegroundColor Green
    Write-Host "  Logs in queue: $($LogQueue.Count) (should be 0)" -ForegroundColor Green
}

Write-Host "`n[POST-MORTEM ANALYSIS]" -ForegroundColor Cyan
Write-Host "What went RIGHT:" -ForegroundColor Green
Write-Host "  1. Used try/finally to ensure cleanup" -ForegroundColor Green
Write-Host "  2. Critical logs written synchronously" -ForegroundColor Green
Write-Host "  3. Dispose-Logger called in finally block" -ForegroundColor Green
Write-Host "  4. All logs preserved for debugging" -ForegroundColor Green

Write-Host "`n[CHECKING LOG FILE]" -ForegroundColor Cyan
if (Test-Path $LogFile) {
    $contents = Get-Content $LogFile
    Write-Host "Log file has $($contents.Count) entries" -ForegroundColor Green

    # Check if error was logged
    $errorLogs = $contents | Where-Object { $_ -like "*ERROR*" -or $_ -like "*FATAL*" -or $_ -like "*CRITICAL*" }

    if ($errorLogs) {
        Write-Host "`nCritical logs found ($($errorLogs.Count) entries):" -ForegroundColor Green
        $errorLogs | ForEach-Object {
            Write-Host "  $_" -ForegroundColor Yellow
        }
    } else {
        Write-Host "`nNo error logs found" -ForegroundColor Gray
    }

    # Show last few logs to confirm everything was captured
    Write-Host "`nLast 5 logs (confirming complete capture):" -ForegroundColor Gray
    $contents | Select-Object -Last 5 | ForEach-Object {
        Write-Host "  $_" -ForegroundColor Gray
    }
}

Write-Host "`n[BEST PRACTICES SUMMARY]" -ForegroundColor Cyan
Write-Host "1. Always use try/finally for cleanup" -ForegroundColor Yellow
Write-Host "2. Write critical logs synchronously" -ForegroundColor Yellow
Write-Host "3. Implement Dispose() or Flush() methods" -ForegroundColor Yellow
Write-Host "4. Consider hybrid approach (sync for errors, async for info)" -ForegroundColor Yellow
Write-Host "5. Test your logging under failure conditions!" -ForegroundColor Yellow