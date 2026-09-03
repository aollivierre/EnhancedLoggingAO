# Simple Async Logger using Start-Job
# PROS: Easy to implement, isolated process
# CONS: Heavy resource usage, slower startup, need to clean up jobs

$LogFile = "C:\code\async\simple-async.log"

# Clear previous log
if (Test-Path $LogFile) { Remove-Item $LogFile -Force }

function Write-AsyncLog {
    param(
        [string]$Message,
        [string]$LogPath = $LogFile
    )

    # Start background job for logging
    $null = Start-Job -ScriptBlock {
        param($msg, $path)
        $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"
        $logEntry = "$timestamp | $msg"
        Add-Content -Path $path -Value $logEntry
    } -ArgumentList $Message, $LogPath
}

# Demo usage
Write-Host "Starting simple async logging demo..." -ForegroundColor Cyan
$startTime = Get-Date

# Log 100 messages
for ($i = 1; $i -le 100; $i++) {
    Write-AsyncLog -Message "Log entry #$i from main thread"

    # Simulate some work
    Start-Sleep -Milliseconds 10

    if ($i % 20 -eq 0) {
        Write-Host "Processed $i items..." -ForegroundColor Yellow
    }
}

$elapsed = (Get-Date) - $startTime
Write-Host "Main script completed in: $($elapsed.TotalSeconds) seconds" -ForegroundColor Green

# Wait for all jobs to complete
Write-Host "Waiting for background jobs to complete..." -ForegroundColor Yellow
Get-Job | Wait-Job | Out-Null

# Clean up jobs
$jobCount = (Get-Job).Count
Get-Job | Remove-Job
Write-Host "Cleaned up $jobCount background jobs" -ForegroundColor Green

# Show log file
Write-Host "`nLog file contents (first 10 lines):" -ForegroundColor Cyan
Get-Content $LogFile -Head 10

Write-Host "`nTotal log entries: $((Get-Content $LogFile).Count)" -ForegroundColor Green