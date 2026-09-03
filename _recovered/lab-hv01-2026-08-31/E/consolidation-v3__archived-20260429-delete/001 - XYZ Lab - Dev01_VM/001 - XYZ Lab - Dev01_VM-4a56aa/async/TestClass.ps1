class TestLogger {
    [string]$Name = "TestLogger"
    [int]$Count = 0

    [void] Log([string]$message) {
        $this.Count++
        Write-Host "[$($this.Name)] $message (Count: $($this.Count))"
    }
}
