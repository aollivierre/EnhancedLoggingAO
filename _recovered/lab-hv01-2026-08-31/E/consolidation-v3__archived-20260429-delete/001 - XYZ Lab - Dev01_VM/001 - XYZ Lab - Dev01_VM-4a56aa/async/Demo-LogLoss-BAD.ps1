# DEMO: LOG LOSS SCENARIO - What NOT to do!
# This shows how logs can be lost with improper async handling

Write-Host "`n===========================================" -ForegroundColor Red
Write-Host "  LOG LOSS DEMONSTRATION (BAD EXAMPLE)" -ForegroundColor Red
Write-Host "===========================================" -ForegroundColor Red

$LogFile = "C:\code\async\logloss-bad.log"
Remove-Item $LogFile -Force -ErrorAction SilentlyContinue

# Setup async logger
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

            $batch += $msg

            # Batch write every 20 messages with delay
            if ($batch.Count -ge 20) {
                Start-Sleep -Milliseconds 300  # Simulate slow disk I/O
                Add-Content -Path $logPath -Value $batch
                $batch = @()
            }
        } else {
            Start-Sleep -Milliseconds 100
        }
    }
}).AddArgument($LogQueue).AddArgument($LogFile)

$AsyncHandle = $Writer.BeginInvoke()

function Write-Log {
    param([string]$Message)
    $timestamp = Get-Date -Format "HH:mm:ss.fff"
    $LogQueue.Enqueue("$timestamp | $Message")
}

# SIMULATE A TYPICAL SCRIPT
Write-Host "`nSimulating a script that exits without cleanup..." -ForegroundColor Yellow

# Important startup logs
Write-Log "APPLICATION STARTED"
Write-Log "Configuration loaded"
Write-Log "Database connected"

# Process some items
Write-Host "Processing items..." -ForegroundColor Yellow
for ($i = 1; $i -le 50; $i++) {
    Write-Log "Processing item #$i"

    # Simulate an error condition
    if ($i -eq 35) {
        Write-Log "ERROR: Critical failure at item #35!"
        Write-Log "Stack trace: System.Exception at line 35"
        Write-Log "Attempting recovery..."
        Write-Log "Recovery failed!"
        Write-Log "FATAL: Application must terminate"

        Write-Host "`nERROR OCCURRED! Script exiting immediately!" -ForegroundColor Red
        Write-Host "Queue has $($LogQueue.Count) logs pending..." -ForegroundColor Yellow

        # BAD: Script exits without cleanup!
        Write-Host "Simulating abrupt exit (no disposal)..." -ForegroundColor Red

        # Check what got written
        Start-Sleep -Milliseconds 100  # Give a tiny bit of time
        $written = if (Test-Path $LogFile) { (Get-Content $LogFile).Count } else { 0 }

        Write-Host "`n[AT EXIT TIME]" -ForegroundColor Red
        Write-Host "  Logs written to disk: $written" -ForegroundColor Yellow
        Write-Host "  Logs still in queue (LOST!): $($LogQueue.Count)" -ForegroundColor Red
        Write-Host "  Total logs attempted: $($written + $LogQueue.Count)" -ForegroundColor Yellow

        # Simulate what happens when script terminates
        Write-Host "`n[SIMULATING SCRIPT TERMINATION]" -ForegroundColor Red
        Write-Host "PowerShell process ends..." -ForegroundColor Red
        Write-Host "Background runspace terminated!" -ForegroundColor Red
        Write-Host "Queue contents LOST FOREVER!" -ForegroundColor Red

        # Force stop the writer to simulate termination
        $Writer.Stop()
        $Writer.Dispose()

        break
    }
}

Write-Host "`n[POST-MORTEM ANALYSIS]" -ForegroundColor Cyan
Write-Host "What went wrong:" -ForegroundColor Yellow
Write-Host "  1. Script exited without calling Dispose()" -ForegroundColor Red
Write-Host "  2. Background writer was killed mid-batch" -ForegroundColor Red
Write-Host "  3. Critical error logs were NEVER written!" -ForegroundColor Red
Write-Host "  4. Debugging will be impossible - no error details saved" -ForegroundColor Red

Write-Host "`n[CHECKING LOG FILE]" -ForegroundColor Cyan
if (Test-Path $LogFile) {
    $contents = Get-Content $LogFile
    Write-Host "Log file has only $($contents.Count) entries:" -ForegroundColor Yellow

    # Show what WAS written
    Write-Host "`nFirst few logs (what survived):" -ForegroundColor Gray
    $contents | Select-Object -First 5 | ForEach-Object {
        Write-Host "  $_" -ForegroundColor Gray
    }

    Write-Host "`nLast few logs:" -ForegroundColor Gray
    $contents | Select-Object -Last 5 | ForEach-Object {
        Write-Host "  $_" -ForegroundColor Gray
    }

    # Check if error was logged
    $errorLogged = $contents | Where-Object { $_ -like "*ERROR*" -or $_ -like "*FATAL*" }
    if ($errorLogged) {
        Write-Host "`nError messages found: YES" -ForegroundColor Green
    } else {
        Write-Host "`nError messages found: NO - CRITICAL LOGS LOST!" -ForegroundColor Red
    }
} else {
    Write-Host "NO LOG FILE CREATED AT ALL!" -ForegroundColor Red
}

Write-Host "`n[LESSON]" -ForegroundColor Cyan
Write-Host "Without proper cleanup, async logging can lose critical data!" -ForegroundColor Yellow
Write-Host "The most important logs (errors) are often the ones that get lost!" -ForegroundColor Red