# Performance Comparison - Sync vs Async Logging Methods
# This script compares all logging methods for performance

$TestIterations = 500

# Clean up any existing logs
Get-ChildItem -Path "C:\code\async" -Filter "*.log" | Remove-Item -Force

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  LOGGING PERFORMANCE COMPARISON TEST" -ForegroundColor Cyan
Write-Host "  Testing with $TestIterations log entries" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

# 1. SYNCHRONOUS LOGGING (Baseline)
Write-Host "1. SYNCHRONOUS Logging (Baseline)" -ForegroundColor Yellow
$syncLog = "C:\code\async\sync.log"
$syncStart = Get-Date

for ($i = 1; $i -le $TestIterations; $i++) {
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"
    Add-Content -Path $syncLog -Value "$timestamp | Sync log entry #$i"
}

$syncTime = (Get-Date) - $syncStart
Write-Host "   Time: $($syncTime.TotalSeconds) seconds" -ForegroundColor Green
Write-Host "   Blocking: YES - Script waits for each write" -ForegroundColor Red

# 2. START-JOB ASYNC
Write-Host "`n2. START-JOB Async Logging" -ForegroundColor Yellow
$jobLog = "C:\code\async\job.log"
$jobStart = Get-Date
$jobs = @()

for ($i = 1; $i -le $TestIterations; $i++) {
    $jobs += Start-Job -ScriptBlock {
        param($msg, $path)
        $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"
        Add-Content -Path $path -Value "$timestamp | $msg"
    } -ArgumentList "Job log entry #$i", $jobLog
}

$jobMainTime = (Get-Date) - $jobStart
Write-Host "   Main thread time: $($jobMainTime.TotalSeconds) seconds" -ForegroundColor Green
Write-Host "   Blocking: NO - Main thread continues" -ForegroundColor Green

# Wait for jobs
$jobs | Wait-Job | Out-Null
$jobTotalTime = (Get-Date) - $jobStart
$jobs | Remove-Job
Write-Host "   Total time (with cleanup): $($jobTotalTime.TotalSeconds) seconds" -ForegroundColor Yellow
Write-Host "   Resource usage: HIGH - Each job is a separate process" -ForegroundColor Red

# 3. RUNSPACE ASYNC
Write-Host "`n3. RUNSPACE Async Logging" -ForegroundColor Yellow
$runspaceLog = "C:\code\async\runspace.log"
$runspacePool = [RunspaceFactory]::CreateRunspacePool(1, 10)
$runspacePool.Open()
$runspaceOps = @()
$runspaceStart = Get-Date

for ($i = 1; $i -le $TestIterations; $i++) {
    $ps = [PowerShell]::Create()
    $ps.RunspacePool = $runspacePool

    $null = $ps.AddScript({
        param($msg, $path)
        $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"
        Add-Content -Path $path -Value "$timestamp | $msg"
    }).AddArgument("Runspace log entry #$i").AddArgument($runspaceLog)

    $runspaceOps += @{
        PowerShell = $ps
        Handle = $ps.BeginInvoke()
    }
}

$runspaceMainTime = (Get-Date) - $runspaceStart
Write-Host "   Main thread time: $($runspaceMainTime.TotalSeconds) seconds" -ForegroundColor Green
Write-Host "   Blocking: NO - Main thread continues" -ForegroundColor Green

# Wait for runspaces
foreach ($op in $runspaceOps) {
    $null = $op.PowerShell.EndInvoke($op.Handle)
    $op.PowerShell.Dispose()
}
$runspacePool.Close()
$runspacePool.Dispose()

$runspaceTotalTime = (Get-Date) - $runspaceStart
Write-Host "   Total time (with cleanup): $($runspaceTotalTime.TotalSeconds) seconds" -ForegroundColor Yellow
Write-Host "   Resource usage: MEDIUM - Shared thread pool" -ForegroundColor Yellow

# 4. QUEUE-BASED BATCH ASYNC
Write-Host "`n4. QUEUE-BASED Batch Async Logging" -ForegroundColor Yellow
$queueLog = "C:\code\async\queue.log"
Add-Type -AssemblyName System.Collections.Concurrent
$queue = [System.Collections.Concurrent.ConcurrentQueue[string]]::new()

# Start batch writer
$batchWriter = [PowerShell]::Create()
$null = $batchWriter.AddScript({
    param($q, $path)
    $batch = New-Object System.Collections.Generic.List[string]
    while ($true) {
        $msg = $null
        if ($q.TryDequeue([ref]$msg)) {
            if ($msg -eq "STOP") {
                if ($batch.Count -gt 0) {
                    Add-Content -Path $path -Value $batch
                }
                break
            }
            $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"
            $batch.Add("$timestamp | $msg")
            if ($batch.Count -ge 50) {
                Add-Content -Path $path -Value $batch
                $batch.Clear()
            }
        } else {
            if ($batch.Count -gt 0) {
                Add-Content -Path $path -Value $batch
                $batch.Clear()
            }
            Start-Sleep -Milliseconds 10
        }
    }
}).AddArgument($queue).AddArgument($queueLog)

$writerHandle = $batchWriter.BeginInvoke()
$queueStart = Get-Date

for ($i = 1; $i -le $TestIterations; $i++) {
    $queue.Enqueue("Queue log entry #$i")
}

$queueMainTime = (Get-Date) - $queueStart
Write-Host "   Main thread time: $($queueMainTime.TotalSeconds) seconds" -ForegroundColor Green
Write-Host "   Blocking: NO - Just adds to queue" -ForegroundColor Green

# Stop batch writer
$queue.Enqueue("STOP")
$null = $batchWriter.EndInvoke($writerHandle)
$batchWriter.Dispose()

$queueTotalTime = (Get-Date) - $queueStart
Write-Host "   Total time (with flush): $($queueTotalTime.TotalSeconds) seconds" -ForegroundColor Yellow
Write-Host "   Resource usage: LOW - Single background thread" -ForegroundColor Green
Write-Host "   Batch efficiency: HIGH - Writes multiple entries at once" -ForegroundColor Green

# SUMMARY
Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  PERFORMANCE SUMMARY" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan

$results = @(
    [PSCustomObject]@{
        Method = "Synchronous"
        MainThreadTime = $syncTime.TotalSeconds
        TotalTime = $syncTime.TotalSeconds
        Blocking = "YES"
        ResourceUsage = "None"
        BestFor = "Critical logs that MUST be written"
    },
    [PSCustomObject]@{
        Method = "Start-Job"
        MainThreadTime = $jobMainTime.TotalSeconds
        TotalTime = $jobTotalTime.TotalSeconds
        Blocking = "NO"
        ResourceUsage = "HIGH"
        BestFor = "Isolated, infrequent logging"
    },
    [PSCustomObject]@{
        Method = "Runspace"
        MainThreadTime = $runspaceMainTime.TotalSeconds
        TotalTime = $runspaceTotalTime.TotalSeconds
        Blocking = "NO"
        ResourceUsage = "MEDIUM"
        BestFor = "Frequent async operations"
    },
    [PSCustomObject]@{
        Method = "Queue-Batch"
        MainThreadTime = $queueMainTime.TotalSeconds
        TotalTime = $queueTotalTime.TotalSeconds
        Blocking = "NO"
        ResourceUsage = "LOW"
        BestFor = "High-volume logging scenarios"
    }
)

$results | Format-Table -AutoSize

Write-Host "`nRECOMMENDATION:" -ForegroundColor Cyan
Write-Host "- For production high-volume logging: Use Queue-Batch method" -ForegroundColor Green
Write-Host "- For simple scripts: Use Runspace method" -ForegroundColor Green
Write-Host "- For critical must-capture events: Use Synchronous" -ForegroundColor Yellow
Write-Host "- Avoid Start-Job for frequent logging (too heavy)" -ForegroundColor Red

# Verify all logs were written
Write-Host "`nLog Entry Verification:" -ForegroundColor Cyan
Get-ChildItem -Path "C:\code\async" -Filter "*.log" | ForEach-Object {
    $count = (Get-Content $_.FullName).Count
    $status = if ($count -eq $TestIterations) { "[OK]" } else { "[FAIL]" }
    Write-Host "  $status $($_.Name): $count entries" -ForegroundColor $(if ($count -eq $TestIterations) { "Green" } else { "Red" })
}