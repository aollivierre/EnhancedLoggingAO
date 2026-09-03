# Queue-based Batch Async Logger
# PROS: Most efficient, batches writes, minimal overhead
# CONS: Most complex, logs written in batches (more delay)

$LogFile = "C:\code\async\queue-async.log"

# Clear previous log
if (Test-Path $LogFile) { Remove-Item $LogFile -Force }

# Create thread-safe queue
Add-Type -AssemblyName System.Collections.Concurrent
$LogQueue = [System.Collections.Concurrent.ConcurrentQueue[string]]::new()

# Create background runspace for batch writing
$BatchWriter = [PowerShell]::Create()
$null = $BatchWriter.AddScript({
    param($queue, $logPath)

    $batchSize = 10
    $maxWaitMs = 500
    $batch = New-Object System.Collections.Generic.List[string]
    $lastWrite = Get-Date

    while ($true) {
        $message = $null

        # Try to dequeue a message
        if ($queue.TryDequeue([ref]$message)) {
            if ($message -eq "STOP") {
                # Write remaining batch and exit
                if ($batch.Count -gt 0) {
                    Add-Content -Path $logPath -Value $batch
                }
                break
            }

            $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"
            $batch.Add("$timestamp | $message")

            # Write batch if it's full
            if ($batch.Count -ge $batchSize) {
                Add-Content -Path $logPath -Value $batch
                $batch.Clear()
                $lastWrite = Get-Date
            }
        }
        else {
            # No messages, check if we should flush based on time
            if ($batch.Count -gt 0 -and ((Get-Date) - $lastWrite).TotalMilliseconds -gt $maxWaitMs) {
                Add-Content -Path $logPath -Value $batch
                $batch.Clear()
                $lastWrite = Get-Date
            }

            # Small sleep to prevent CPU spinning
            Start-Sleep -Milliseconds 50
        }
    }
}).AddArgument($LogQueue).AddArgument($LogFile)

# Start the batch writer
$AsyncHandle = $BatchWriter.BeginInvoke()

function Write-QueueLog {
    param([string]$Message)

    # Just add to queue - instant return
    $LogQueue.Enqueue($Message)
}

# Demo usage
Write-Host "Starting queue-based batch async logging demo..." -ForegroundColor Cyan
$startTime = Get-Date

# Log 100 messages
for ($i = 1; $i -le 100; $i++) {
    Write-QueueLog -Message "Queue log entry #$i from main thread"

    # Simulate some work
    Start-Sleep -Milliseconds 10

    if ($i % 20 -eq 0) {
        Write-Host "Processed $i items..." -ForegroundColor Yellow
        Write-Host "  Queue depth: $($LogQueue.Count)" -ForegroundColor Gray
    }
}

$elapsed = (Get-Date) - $startTime
Write-Host "Main script completed in: $($elapsed.TotalSeconds) seconds" -ForegroundColor Green

# Signal batch writer to stop and wait for completion
Write-Host "Flushing queue and stopping batch writer..." -ForegroundColor Yellow
$LogQueue.Enqueue("STOP")
$null = $BatchWriter.EndInvoke($AsyncHandle)
$BatchWriter.Dispose()

Write-Host "Batch writer stopped" -ForegroundColor Green

# Show log file
Write-Host "`nLog file contents (first 10 lines):" -ForegroundColor Cyan
Get-Content $LogFile -Head 10

Write-Host "`nTotal log entries: $((Get-Content $LogFile).Count)" -ForegroundColor Green