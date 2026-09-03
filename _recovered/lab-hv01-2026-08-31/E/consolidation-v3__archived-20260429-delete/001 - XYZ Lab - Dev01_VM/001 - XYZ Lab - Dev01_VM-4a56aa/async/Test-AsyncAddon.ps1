# Let's ACTUALLY TEST this thing!

Write-Host "Testing the async logging addon..." -ForegroundColor Cyan

# First, let's test if we can even load it
try {
    . "C:\code\Win11UpgradeScheduler\detection\AsyncLogging-Addon.ps1"
    Write-Host "✓ Addon loaded successfully" -ForegroundColor Green
} catch {
    Write-Host "✗ Failed to load addon: $_" -ForegroundColor Red
    exit 1
}

# Test Initialize
try {
    Initialize-AsyncLogging
    Write-Host "✓ Initialize-AsyncLogging worked" -ForegroundColor Green
} catch {
    Write-Host "✗ Initialize failed: $_" -ForegroundColor Red
    exit 1
}

# Test if the function exists and works
try {
    Write-DetectionUnifiedLog -Message "Test message 1" -Level INFO
    Write-DetectionUnifiedLog -Message "Test message 2" -Level WARNING
    Write-DetectionUnifiedLog -Message "Test message 3" -Level ERROR
    Write-Host "✓ Write-DetectionUnifiedLog calls worked" -ForegroundColor Green
} catch {
    Write-Host "✗ Write function failed: $_" -ForegroundColor Red
    exit 1
}

# Test Dispose
try {
    Dispose-AsyncLogging
    Write-Host "✓ Dispose-AsyncLogging worked" -ForegroundColor Green
} catch {
    Write-Host "✗ Dispose failed: $_" -ForegroundColor Red
    exit 1
}

# Check if log file was created
Start-Sleep -Seconds 1
$logFiles = Get-ChildItem "C:\ProgramData\Win11UpgradeScheduler\Logs\Detection" -Recurse -Filter "*.log" -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -gt (Get-Date).AddMinutes(-1) }

if ($logFiles) {
    Write-Host "✓ Log files created:" -ForegroundColor Green
    foreach ($file in $logFiles) {
        Write-Host "  - $($file.FullName)" -ForegroundColor Gray
        $content = Get-Content $file.FullName
        Write-Host "    Lines written: $($content.Count)" -ForegroundColor Gray
        if ($content.Count -gt 0) {
            Write-Host "    Sample: $($content[0])" -ForegroundColor Gray
        }
    }
} else {
    Write-Host "✗ No log files found!" -ForegroundColor Red
}

Write-Host "`nTest complete!" -ForegroundColor Cyan