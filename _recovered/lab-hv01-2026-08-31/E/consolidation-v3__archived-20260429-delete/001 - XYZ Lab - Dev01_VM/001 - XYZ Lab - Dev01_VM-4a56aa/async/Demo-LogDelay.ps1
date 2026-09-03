# DEMO: Async Logging Delay Visualization
# Shows exactly when logs are written vs when script continues

Write-Host "`n===========================================" -ForegroundColor Cyan
Write-Host "  ASYNC LOG DELAY DEMONSTRATION" -ForegroundColor Cyan
Write-Host "===========================================" -ForegroundColor Cyan

$LogFile = "C:\code\async\delay-demo.log"
Remove-Item $LogFile -Force -ErrorAction SilentlyContinue

# Create queue-based async logger
Add-Type -AssemblyName System.Collections.Concurrent
$LogQueue = [System.Collections.Concurrent.ConcurrentQueue[string]]::new()

# Start background writer with intentional delay to show the effect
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

            $batch += $msg

            # Write every 10 messages or after delay
            if ($batch.Count -ge 10) {
                # INTENTIONAL DELAY to demonstrate async behavior
                Start-Sleep -Milliseconds 500

                Add-Content -Path $logPath -Value $batch
                $batch = @()
            }
        } else {
            if ($batch.Count -gt 0) {
                Start-Sleep -Milliseconds 500
                Add-Content -Path $logPath -Value $batch
                $batch = @()
            }
            Start-Sleep -Milliseconds 50
        }
    }
}).AddArgument($LogQueue).AddArgument($LogFile)

$AsyncHandle = $Writer.BeginInvoke()

function Write-AsyncLog {
    param([string]$Message)
    $timestamp = Get-Date -Format "HH:mm:ss.fff"
    $LogQueue.Enqueue("$timestamp | $Message")
}

# DEMONSTRATION
Write-Host "`n[MAIN THREAD]" -ForegroundColor Yellow

$scriptStart = Get-Date
Write-Host "$((Get-Date).ToString('HH:mm:ss.fff')) - Script starts" -ForegroundColor Green

# Add 30 log entries rapidly
Write-Host "$((Get-Date).ToString('HH:mm:ss.fff')) - Adding 30 logs to queue..." -ForegroundColor Yellow
for ($i = 1; $i -le 30; $i++) {
    Write-AsyncLog "Log entry #$i"
}

Write-Host "$((Get-Date).ToString('HH:mm:ss.fff')) - Finished adding logs (Queue depth: $($LogQueue.Count))" -ForegroundColor Green
Write-Host "$((Get-Date).ToString('HH:mm:ss.fff')) - Main script continues immediately!" -ForegroundColor Green

# Check if logs are written yet
Write-Host "`n[CHECK 1] Immediately after queuing:" -ForegroundColor Cyan
$logCount = if (Test-Path $LogFile) { (Get-Content $LogFile).Count } else { 0 }
Write-Host "  Logs written to disk: $logCount / 30" -ForegroundColor $(if ($logCount -eq 30) { "Green" } else { "Red" })
Write-Host "  Logs still in queue: $($LogQueue.Count)" -ForegroundColor Yellow

# Do some other work
Write-Host "`n$((Get-Date).ToString('HH:mm:ss.fff')) - Main script doing other work..." -ForegroundColor Yellow
Start-Sleep -Seconds 1

# Check again
Write-Host "`n[CHECK 2] After 1 second:" -ForegroundColor Cyan
$logCount = if (Test-Path $LogFile) { (Get-Content $LogFile).Count } else { 0 }
Write-Host "  Logs written to disk: $logCount / 30" -ForegroundColor $(if ($logCount -eq 30) { "Green" } else { "Yellow" })
Write-Host "  Logs still in queue: $($LogQueue.Count)" -ForegroundColor Yellow

# Wait a bit more
Start-Sleep -Seconds 1

# Check again
Write-Host "`n[CHECK 3] After 2 seconds:" -ForegroundColor Cyan
$logCount = if (Test-Path $LogFile) { (Get-Content $LogFile).Count } else { 0 }
Write-Host "  Logs written to disk: $logCount / 30" -ForegroundColor $(if ($logCount -eq 30) { "Green" } else { "Yellow" })
Write-Host "  Logs still in queue: $($LogQueue.Count)" -ForegroundColor Yellow

Write-Host "`n$((Get-Date).ToString('HH:mm:ss.fff')) - Script would normally exit here!" -ForegroundColor Magenta
$mainThreadTime = ((Get-Date) - $scriptStart).TotalSeconds
Write-Host "Main thread execution time: $($mainThreadTime) seconds" -ForegroundColor Green

Write-Host "`n[CLEANUP PHASE]" -ForegroundColor Yellow
Write-Host "$((Get-Date).ToString('HH:mm:ss.fff')) - Now properly disposing logger..." -ForegroundColor Cyan

# Proper cleanup
$LogQueue.Enqueue("STOP")
$null = $Writer.EndInvoke($AsyncHandle)
$Writer.Dispose()

Write-Host "$((Get-Date).ToString('HH:mm:ss.fff')) - Logger disposed" -ForegroundColor Green

# Final check
Write-Host "`n[FINAL CHECK] After proper disposal:" -ForegroundColor Cyan
$logCount = if (Test-Path $LogFile) { (Get-Content $LogFile).Count } else { 0 }
Write-Host "  Logs written to disk: $logCount / 30" -ForegroundColor Green
Write-Host "  Logs still in queue: $($LogQueue.Count)" -ForegroundColor Green

$totalTime = ((Get-Date) - $scriptStart).TotalSeconds
Write-Host "`nTotal time (with cleanup): $($totalTime) seconds" -ForegroundColor Yellow

# Show the actual log file
Write-Host "`n[LOG FILE CONTENTS]" -ForegroundColor Cyan
if (Test-Path $LogFile) {
    Get-Content $LogFile | Select-Object -First 5 | ForEach-Object {
        Write-Host "  $_" -ForegroundColor Gray
    }
    Write-Host "  ..." -ForegroundColor Gray
    Write-Host "  (Total: $logCount entries)" -ForegroundColor Gray
} else {
    Write-Host "  No log file found!" -ForegroundColor Red
}