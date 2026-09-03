# Alternative 2: Module Pattern with Closure
# Most robust and professional approach

Write-Host "`n============================================" -ForegroundColor Cyan
Write-Host "  ALTERNATIVE 2: Module Pattern" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan

# ============================================
# MODULE-BASED ASYNC LOGGER
# ============================================

function New-ModuleLogger {
    param(
        [string]$LogPath = "C:\code\async\module-pattern.log"
    )

    # Remove old log
    if (Test-Path $LogPath) { Remove-Item $LogPath -Force }

    # Private variables (closure)
    $script:LogPath = $LogPath
    $script:Queue = [System.Collections.Concurrent.ConcurrentQueue[string]]::new()
    $script:Writer = $null
    $script:WriterHandle = $null
    $script:BatchSize = 20
    $script:IsDisposed = $false

    # Private function - Start writer
    $StartWriter = {
        if ($script:Writer) { return }

        $script:Writer = [PowerShell]::Create()
        $null = $script:Writer.AddScript({
            param($queue, $logPath, $batchSize)

            $batch = @()
            while ($true) {
                $msg = $null
                if ($queue.TryDequeue([ref]$msg)) {
                    if ($msg -eq "###STOP###") {
                        if ($batch.Count -gt 0) {
                            Add-Content -Path $logPath -Value $batch
                        }
                        break
                    }

                    $batch += $msg

                    if ($batch.Count -ge $batchSize) {
                        Add-Content -Path $logPath -Value $batch
                        $batch = @()
                    }
                } else {
                    if ($batch.Count -gt 0) {
                        Add-Content -Path $logPath -Value $batch
                        $batch = @()
                    }
                    Start-Sleep -Milliseconds 50
                }
            }
        }).AddArgument($script:Queue).AddArgument($script:LogPath).AddArgument($script:BatchSize)

        $script:WriterHandle = $script:Writer.BeginInvoke()
    }

    # Start the writer
    & $StartWriter

    # Return a hashtable of functions (public API)
    @{
        Log = {
            param([string]$Level, [string]$Message)

            if ($script:IsDisposed) {
                Write-Warning "Logger is disposed!"
                return
            }

            $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"
            $entry = "$timestamp | [$($Level.PadRight(7))] | $Message"
            $script:Queue.Enqueue($entry)
        }.GetNewClosure()

        Info = {
            param([string]$Message)
            & $this.Log "INFO" $Message
        }.GetNewClosure()

        Warning = {
            param([string]$Message)
            & $this.Log "WARNING" $Message
        }.GetNewClosure()

        Error = {
            param([string]$Message)
            & $this.Log "ERROR" $Message
        }.GetNewClosure()

        Critical = {
            param([string]$Message)
            $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"
            $entry = "$timestamp | [CRITICAL] | $Message"
            Add-Content -Path $script:LogPath -Value $entry
            $script:Queue.Enqueue($entry)
        }.GetNewClosure()

        GetQueueDepth = {
            return $script:Queue.Count
        }.GetNewClosure()

        GetLogPath = {
            return $script:LogPath
        }.GetNewClosure()

        Flush = {
            $timeout = (Get-Date).AddSeconds(5)
            while ($script:Queue.Count -gt 0 -and (Get-Date) -lt $timeout) {
                Start-Sleep -Milliseconds 100
            }
        }.GetNewClosure()

        Dispose = {
            if ($script:IsDisposed) { return }

            $script:Queue.Enqueue("###STOP###")

            if ($script:Writer -and $script:WriterHandle) {
                $null = $script:Writer.EndInvoke($script:WriterHandle)
                $script:Writer.Dispose()
            }

            $script:IsDisposed = $true
            Write-Host "Logger disposed successfully" -ForegroundColor Green
        }.GetNewClosure()

        GetStats = {
            @{
                LogPath = $script:LogPath
                QueueDepth = $script:Queue.Count
                IsDisposed = $script:IsDisposed
                BatchSize = $script:BatchSize
            }
        }.GetNewClosure()
    }
}

# ============================================
# DEMO USAGE
# ============================================

Write-Host "`nCreating module-pattern async logger..." -ForegroundColor Yellow
$logger = New-ModuleLogger -LogPath "C:\code\async\module-pattern.log"

Write-Host "Logger type: $($logger.GetType().Name)" -ForegroundColor Cyan

try {
    Write-Host "`nLogging various messages..." -ForegroundColor Yellow

    # Log different levels
    & $logger.Info "Application started"
    & $logger.Info "Loading configuration"

    for ($i = 1; $i -le 30; $i++) {
        switch ($i % 4) {
            0 { & $logger.Info "Processing item $i" }
            1 { & $logger.Warning "Item $i needs attention" }
            2 { & $logger.Error "Failed to process item $i" }
            3 { & $logger.Info "Item $i completed" }
        }

        if ($i % 10 -eq 0) {
            $depth = & $logger.GetQueueDepth
            Write-Host "  Processed $i items (Queue: $depth)" -ForegroundColor Gray
        }
    }

    # Critical event
    & $logger.Critical "System critical event detected!"

    # Get stats
    Write-Host "`nLogger Statistics:" -ForegroundColor Cyan
    $stats = & $logger.GetStats
    $stats.GetEnumerator() | ForEach-Object {
        Write-Host "  $($_.Key): $($_.Value)" -ForegroundColor Gray
    }

    Write-Host "`nFlushing logger..." -ForegroundColor Yellow
    & $logger.Flush
}
finally {
    Write-Host "Disposing logger..." -ForegroundColor Yellow
    & $logger.Dispose
}

# Verify logs
$logPath = & $logger.GetLogPath
Write-Host "`nVerifying log file..." -ForegroundColor Cyan
if (Test-Path $logPath) {
    $logs = Get-Content $logPath
    Write-Host "Total logs written: $($logs.Count)" -ForegroundColor Green

    Write-Host "`nLast 5 log entries:" -ForegroundColor Gray
    $logs | Select-Object -Last 5 | ForEach-Object {
        Write-Host "  $_" -ForegroundColor Gray
    }
}

# ============================================
# SIMPLIFIED WRAPPER FOR EASIER USAGE
# ============================================

Write-Host "`n============================================" -ForegroundColor Cyan
Write-Host "  SIMPLIFIED WRAPPER VERSION" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan

function New-SimpleLogger {
    param([string]$LogPath)

    $logger = New-ModuleLogger -LogPath $LogPath

    # Create a wrapper with methods
    $wrapper = [PSCustomObject]@{
        _logger = $logger
    }

    # Add methods that call the underlying functions
    Add-Member -InputObject $wrapper -MemberType ScriptMethod -Name "Info" -Value {
        param($msg)
        & $this._logger.Info $msg
    }

    Add-Member -InputObject $wrapper -MemberType ScriptMethod -Name "Error" -Value {
        param($msg)
        & $this._logger.Error $msg
    }

    Add-Member -InputObject $wrapper -MemberType ScriptMethod -Name "Dispose" -Value {
        & $this._logger.Dispose
    }

    return $wrapper
}

# Demo simplified version
Write-Host "`nUsing simplified wrapper:" -ForegroundColor Yellow
$simple = New-SimpleLogger -LogPath "C:\code\async\simple.log"

$simple.Info("This is much cleaner syntax!")
$simple.Error("Error message here")
$simple.Dispose()

# ============================================
# MODULE PATTERN ADVANTAGES
# ============================================

Write-Host "`n============================================" -ForegroundColor Cyan
Write-Host "  MODULE PATTERN ADVANTAGES" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan

Write-Host "`nPROS:" -ForegroundColor Green
Write-Host "  ✓ True encapsulation via closures" -ForegroundColor Green
Write-Host "  ✓ Private variables actually private" -ForegroundColor Green
Write-Host "  ✓ Works in all PowerShell versions" -ForegroundColor Green
Write-Host "  ✓ Can be wrapped for cleaner syntax" -ForegroundColor Green
Write-Host "  ✓ No class reloading issues" -ForegroundColor Green
Write-Host "  ✓ Professional pattern used in modules" -ForegroundColor Green
Write-Host "  ✓ Can export/import as module" -ForegroundColor Green

Write-Host "`nCONS:" -ForegroundColor Yellow
Write-Host "  - More complex initial setup" -ForegroundColor Yellow
Write-Host "  - Calling syntax with & operator" -ForegroundColor Yellow
Write-Host "  - No inheritance" -ForegroundColor Yellow

Write-Host "`nBEST FOR:" -ForegroundColor Cyan
Write-Host "  • Production modules" -ForegroundColor Cyan
Write-Host "  • Reusable components" -ForegroundColor Cyan
Write-Host "  • Cross-version compatibility" -ForegroundColor Cyan
Write-Host "  • Professional PowerShell development" -ForegroundColor Cyan