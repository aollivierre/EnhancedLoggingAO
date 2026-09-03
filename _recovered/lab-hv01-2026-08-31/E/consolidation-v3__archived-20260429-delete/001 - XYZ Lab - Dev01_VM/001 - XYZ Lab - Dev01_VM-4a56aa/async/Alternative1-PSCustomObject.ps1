# Alternative 1: PSCustomObject with Methods
# More reliable and compatible than classes

Write-Host "`n============================================" -ForegroundColor Cyan
Write-Host "  ALTERNATIVE 1: PSCustomObject Pattern" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan

# ============================================
# CREATING AN ASYNC LOGGER WITH PSCustomObject
# ============================================

function New-AsyncLogger {
    param(
        [string]$LogPath = "C:\code\async\pscustomobject.log"
    )

    # Remove old log
    if (Test-Path $LogPath) { Remove-Item $LogPath -Force }

    # Create the logger object
    $logger = [PSCustomObject]@{
        # Properties
        LogPath = $LogPath
        Queue = [System.Collections.Concurrent.ConcurrentQueue[string]]::new()
        Writer = $null
        WriterHandle = $null
        BatchSize = 20
        IsDisposed = $false

        # Methods as ScriptBlocks
        Log = {
            param([string]$Level, [string]$Message)

            if ($this.IsDisposed) {
                Write-Warning "Logger is disposed!"
                return
            }

            $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"
            $entry = "$timestamp | [$($Level.PadRight(7))] | $Message"
            $this.Queue.Enqueue($entry)
        }.GetNewClosure()

        Info = {
            param([string]$Message)
            $this.Log.Invoke("INFO", $Message)
        }.GetNewClosure()

        Warning = {
            param([string]$Message)
            $this.Log.Invoke("WARNING", $Message)
        }.GetNewClosure()

        Error = {
            param([string]$Message)
            $this.Log.Invoke("ERROR", $Message)
        }.GetNewClosure()

        Critical = {
            param([string]$Message)
            # Critical logs are written synchronously
            $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"
            $entry = "$timestamp | [CRITICAL] | $Message"
            Add-Content -Path $this.LogPath -Value $entry
            $this.Queue.Enqueue($entry)
        }.GetNewClosure()

        Start = {
            if ($this.Writer) { return }

            $this.Writer = [PowerShell]::Create()
            $null = $this.Writer.AddScript({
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
            }).AddArgument($this.Queue).AddArgument($this.LogPath).AddArgument($this.BatchSize)

            $this.WriterHandle = $this.Writer.BeginInvoke()
        }.GetNewClosure()

        GetQueueDepth = {
            return $this.Queue.Count
        }.GetNewClosure()

        Flush = {
            $timeout = (Get-Date).AddSeconds(5)
            while ($this.Queue.Count -gt 0 -and (Get-Date) -lt $timeout) {
                Start-Sleep -Milliseconds 100
            }
        }.GetNewClosure()

        Dispose = {
            if ($this.IsDisposed) { return }

            $this.Queue.Enqueue("###STOP###")

            if ($this.Writer -and $this.WriterHandle) {
                $null = $this.Writer.EndInvoke($this.WriterHandle)
                $this.Writer.Dispose()
            }

            $this.IsDisposed = $true
        }.GetNewClosure()
    }

    # Add method aliases for easier calling
    Add-Member -InputObject $logger -MemberType ScriptMethod -Name "Log" -Value $logger.Log
    Add-Member -InputObject $logger -MemberType ScriptMethod -Name "Info" -Value $logger.Info
    Add-Member -InputObject $logger -MemberType ScriptMethod -Name "Warning" -Value $logger.Warning
    Add-Member -InputObject $logger -MemberType ScriptMethod -Name "Error" -Value $logger.Error
    Add-Member -InputObject $logger -MemberType ScriptMethod -Name "Critical" -Value $logger.Critical
    Add-Member -InputObject $logger -MemberType ScriptMethod -Name "Start" -Value $logger.Start
    Add-Member -InputObject $logger -MemberType ScriptMethod -Name "GetQueueDepth" -Value $logger.GetQueueDepth
    Add-Member -InputObject $logger -MemberType ScriptMethod -Name "Flush" -Value $logger.Flush
    Add-Member -InputObject $logger -MemberType ScriptMethod -Name "Dispose" -Value $logger.Dispose

    # Auto-start the writer
    $logger.Start()

    return $logger
}

# ============================================
# DEMO USAGE
# ============================================

Write-Host "`nCreating PSCustomObject-based async logger..." -ForegroundColor Yellow
$logger = New-AsyncLogger -LogPath "C:\code\async\pscustomobject.log"

Write-Host "Logger type: $($logger.GetType().Name)" -ForegroundColor Cyan

try {
    Write-Host "`nLogging various messages..." -ForegroundColor Yellow

    # Log different levels
    $logger.Info("Application started")
    $logger.Info("Loading configuration")

    for ($i = 1; $i -le 30; $i++) {
        switch ($i % 4) {
            0 { $logger.Info("Processing item $i") }
            1 { $logger.Warning("Item $i needs attention") }
            2 { $logger.Error("Failed to process item $i") }
            3 { $logger.Info("Item $i completed") }
        }

        if ($i % 10 -eq 0) {
            Write-Host "  Processed $i items (Queue: $($logger.GetQueueDepth()))" -ForegroundColor Gray
        }
    }

    # Critical event
    $logger.Critical("System critical event detected!")

    Write-Host "`nFlushing logger..." -ForegroundColor Yellow
    $logger.Flush()
}
finally {
    Write-Host "Disposing logger..." -ForegroundColor Yellow
    $logger.Dispose()
}

# Verify logs
Write-Host "`nVerifying log file..." -ForegroundColor Cyan
if (Test-Path $logger.LogPath) {
    $logs = Get-Content $logger.LogPath
    Write-Host "Total logs written: $($logs.Count)" -ForegroundColor Green

    Write-Host "`nLast 5 log entries:" -ForegroundColor Gray
    $logs | Select-Object -Last 5 | ForEach-Object {
        Write-Host "  $_" -ForegroundColor Gray
    }
}

# ============================================
# ADVANTAGES OF PSCustomObject
# ============================================

Write-Host "`n============================================" -ForegroundColor Cyan
Write-Host "  PSCustomObject ADVANTAGES" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan

Write-Host "`nPROS:" -ForegroundColor Green
Write-Host "  [OK] Works in PowerShell 3.0+" -ForegroundColor Green
Write-Host "  [OK] Can be reloaded without issues" -ForegroundColor Green
Write-Host "  [OK] Serializes to JSON properly" -ForegroundColor Green
Write-Host "  [OK] Better IntelliSense support" -ForegroundColor Green
Write-Host "  [OK] Can be modified at runtime" -ForegroundColor Green
Write-Host "  [OK] Can be easily exported/imported" -ForegroundColor Green
Write-Host "  [OK] Standard PowerShell pattern" -ForegroundColor Green

Write-Host "`nCONS:" -ForegroundColor Yellow
Write-Host "  - No true encapsulation" -ForegroundColor Yellow
Write-Host "  - No inheritance" -ForegroundColor Yellow
Write-Host "  - Methods are ScriptBlocks (slightly slower)" -ForegroundColor Yellow
Write-Host "  - More verbose setup" -ForegroundColor Yellow

# ============================================
# SERIALIZATION TEST
# ============================================

Write-Host "`n[SERIALIZATION TEST]" -ForegroundColor Cyan

# Create a simple object for serialization
$testObj = [PSCustomObject]@{
    Name = "TestLogger"
    Created = Get-Date
    Count = 42
}

$json = $testObj | ConvertTo-Json
Write-Host "Export to JSON:" -ForegroundColor Green
Write-Host $json -ForegroundColor Gray

$imported = $json | ConvertFrom-Json
Write-Host "`nImport from JSON:" -ForegroundColor Green
Write-Host "Type: $($imported.GetType().Name)" -ForegroundColor Green
Write-Host "Name: $($imported.Name)" -ForegroundColor Green
Write-Host "Count: $($imported.Count)" -ForegroundColor Green