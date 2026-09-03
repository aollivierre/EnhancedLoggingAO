Get-ChildItem "C:\ProgramData\Win11UpgradeScheduler\Logs\Detection" -Recurse -Filter "*.log" |
    Where-Object { $_.LastWriteTime -gt (Get-Date).AddMinutes(-5) } |
    Select-Object Name, @{N='Size(KB)';E={[Math]::Round($_.Length/1KB,2)}}, LastWriteTime |
    Sort-Object LastWriteTime -Descending |
    Format-Table -AutoSize