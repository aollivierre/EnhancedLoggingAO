# Runspace-based Async Logger
# PROS: Much faster than Start-Job, lower resource usage, shared memory
# CONS: More complex setup, need to manage runspaces

$LogFile = "C:\code\async\runspace-async.log"

# Clear previous log
if (Test-Path $LogFile) { Remove-Item $LogFile -Force }

# Create runspace pool for better performance
$RunspacePool = [RunspaceFactory]::CreateRunspacePool(1, 5)
$RunspacePool.Open()

# Store all async operations to clean up later
$AsyncOperations = @()

function Write-RunspaceLog {
    param(
        [string]$Message,
        [string]$LogPath = $LogFile
    )

    $PowerShell = [PowerShell]::Create()
    $PowerShell.RunspacePool = $RunspacePool

    $null = $PowerShell.AddScript({
        param($msg, $path)
        $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"
        $logEntry = "$timestamp | $msg"
        Add-Content -Path $path -Value $logEntry
    }).AddArgument($Message).AddArgument($LogPath)

    $AsyncHandle = $PowerShell.BeginInvoke()

    # Store for cleanup
    $script:AsyncOperations += [PSCustomObject]@{
        PowerShell = $PowerShell
        Handle = $AsyncHandle
    }
}

# Demo usage
Write-Host "Starting runspace async logging demo..." -ForegroundColor Cyan
$startTime = Get-Date

# Log 100 messages
for ($i = 1; $i -le 100; $i++) {
    Write-RunspaceLog -Message "Runspace log entry #$i from main thread"

    # Simulate some work
    Start-Sleep -Milliseconds 10

    if ($i % 20 -eq 0) {
        Write-Host "Processed $i items..." -ForegroundColor Yellow
    }
}

$elapsed = (Get-Date) - $startTime
Write-Host "Main script completed in: $($elapsed.TotalSeconds) seconds" -ForegroundColor Green

# Wait for all runspace operations to complete
Write-Host "Waiting for runspace operations to complete..." -ForegroundColor Yellow
foreach ($op in $AsyncOperations) {
    $null = $op.PowerShell.EndInvoke($op.Handle)
    $op.PowerShell.Dispose()
}

# Clean up runspace pool
$RunspacePool.Close()
$RunspacePool.Dispose()

Write-Host "Cleaned up $($AsyncOperations.Count) runspace operations" -ForegroundColor Green

# Show log file
Write-Host "`nLog file contents (first 10 lines):" -ForegroundColor Cyan
Get-Content $LogFile -Head 10

Write-Host "`nTotal log entries: $((Get-Content $LogFile).Count)" -ForegroundColor Green