# PowerShell Classes: The Good, Bad, and Ugly
# This demonstrates real-world issues with PS classes

Write-Host "`n============================================" -ForegroundColor Cyan
Write-Host "  POWERSHELL CLASSES: REALITY CHECK" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan

# ============================================
# ISSUE 1: Version Requirements
# ============================================
Write-Host "`n[ISSUE 1: Version Requirements]" -ForegroundColor Yellow
Write-Host "Classes require PowerShell 5.0+" -ForegroundColor Red
Write-Host "Current version: $($PSVersionTable.PSVersion)" -ForegroundColor Gray

# ============================================
# ISSUE 2: Module Loading Problems
# ============================================
Write-Host "`n[ISSUE 2: Module/Script Loading Problems]" -ForegroundColor Yellow

# Save a class to a file
$classFile = "C:\code\async\TestClass.ps1"
@'
class TestLogger {
    [string]$Name = "TestLogger"
    [int]$Count = 0

    [void] Log([string]$message) {
        $this.Count++
        Write-Host "[$($this.Name)] $message (Count: $($this.Count))"
    }
}
'@ | Set-Content $classFile

# Try to dot-source it multiple times
Write-Host "First load:" -ForegroundColor Gray
. $classFile
$logger1 = [TestLogger]::new()
$logger1.Log("First message")

Write-Host "`nTrying to reload class file..." -ForegroundColor Gray
try {
    . $classFile  # This often causes issues!
    Write-Host "Reload succeeded (rare!)" -ForegroundColor Green
} catch {
    Write-Host "ERROR: Cannot reload class - $_" -ForegroundColor Red
}

# ============================================
# ISSUE 3: Inheritance Limitations
# ============================================
Write-Host "`n[ISSUE 3: Inheritance Issues]" -ForegroundColor Yellow

class BaseLogger {
    [void] Log([string]$msg) {
        Write-Host "Base: $msg"
    }
}

class ChildLogger : BaseLogger {
    # Cannot override properly - no 'override' keyword
    [void] Log([string]$msg) {
        # No super() or base() in constructors
        Write-Host "Child: $msg"
        # Calling parent is awkward
        ([BaseLogger]$this).Log($msg)  # Doesn't work as expected!
    }
}

$child = [ChildLogger]::new()
Write-Host "Inheritance is limited - no proper override mechanism" -ForegroundColor Red

# ============================================
# ISSUE 4: No Interfaces
# ============================================
Write-Host "`n[ISSUE 4: No Interfaces/Contracts]" -ForegroundColor Yellow
Write-Host "PowerShell classes don't support interfaces" -ForegroundColor Red
Write-Host "Can't enforce contracts or multiple inheritance patterns" -ForegroundColor Red

# ============================================
# ISSUE 5: Scope and Visibility Issues
# ============================================
Write-Host "`n[ISSUE 5: Scope Issues]" -ForegroundColor Yellow

class ScopeTest {
    hidden [string]$_private = "hidden"  # 'hidden' not truly private
    [string]$Public = "public"

    [string] GetPrivate() {
        return $this._private
    }
}

$st = [ScopeTest]::new()
Write-Host "Accessing 'hidden' member directly: $($st._private)" -ForegroundColor Red
Write-Host "'hidden' keyword doesn't provide true encapsulation!" -ForegroundColor Red

# ============================================
# ISSUE 6: Performance with Large Objects
# ============================================
Write-Host "`n[ISSUE 6: Performance Issues]" -ForegroundColor Yellow

class DataContainer {
    [System.Collections.ArrayList]$Items = [System.Collections.ArrayList]::new()

    [void] AddItem($item) {
        $null = $this.Items.Add($item)
    }
}

$container = [DataContainer]::new()
$start = Get-Date
for ($i = 1; $i -le 1000; $i++) {
    $container.AddItem("Item $i")
}
$classTime = (Get-Date) - $start

Write-Host "Class-based approach: $($classTime.TotalMilliseconds)ms" -ForegroundColor Yellow

# ============================================
# ISSUE 7: Serialization Problems
# ============================================
Write-Host "`n[ISSUE 7: Serialization Issues]" -ForegroundColor Yellow

class ConfigData {
    [string]$Name = "Config"
    [int]$Value = 42
    [datetime]$Created = (Get-Date)
}

$config = [ConfigData]::new()

# Try to export to JSON
$json = $config | ConvertTo-Json
Write-Host "JSON export works:" -ForegroundColor Green
Write-Host $json -ForegroundColor Gray

# But import is problematic
Write-Host "`nImporting back from JSON..." -ForegroundColor Gray
$imported = $json | ConvertFrom-Json
Write-Host "Type after import: $($imported.GetType().Name)" -ForegroundColor Red
Write-Host "It's a PSCustomObject, not ConfigData!" -ForegroundColor Red

# ============================================
# ISSUE 8: IntelliSense and Debugging
# ============================================
Write-Host "`n[ISSUE 8: IDE Support Issues]" -ForegroundColor Yellow
Write-Host "- Poor IntelliSense support in most editors" -ForegroundColor Red
Write-Host "- Debugging class methods is harder" -ForegroundColor Red
Write-Host "- No proper refactoring tools" -ForegroundColor Red

# ============================================
# ISSUE 9: Static Members Confusion
# ============================================
Write-Host "`n[ISSUE 9: Static Member Issues]" -ForegroundColor Yellow

class StaticTest {
    static [int]$Counter = 0

    static [void] Increment() {
        [StaticTest]::Counter++  # Must use class name, not $this
    }

    [void] ShowCount() {
        # Mixing static and instance is confusing
        Write-Host "Count: $([StaticTest]::Counter)"
    }
}

[StaticTest]::Increment()
[StaticTest]::Increment()
$st1 = [StaticTest]::new()
$st2 = [StaticTest]::new()
Write-Host "Static members shared across all instances (Counter: $([StaticTest]::Counter))" -ForegroundColor Yellow

# ============================================
# ISSUE 10: Using Blocks and Disposal
# ============================================
Write-Host "`n[ISSUE 10: No 'using' Statement]" -ForegroundColor Yellow
Write-Host "No automatic disposal like C# using blocks" -ForegroundColor Red
Write-Host "Must manually call Dispose() in try/finally" -ForegroundColor Red

# ============================================
# SUMMARY
# ============================================
Write-Host "`n============================================" -ForegroundColor Cyan
Write-Host "  WHEN TO USE POWERSHELL CLASSES" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan

Write-Host "`nUSE CLASSES FOR:" -ForegroundColor Green
Write-Host "  [OK] Simple data structures" -ForegroundColor Green
Write-Host "  [OK] DSC (Desired State Configuration) resources" -ForegroundColor Green
Write-Host "  [OK] PowerShell 5+ only environments" -ForegroundColor Green
Write-Host "  [OK] Internal script organization" -ForegroundColor Green

Write-Host "`nAVOID CLASSES FOR:" -ForegroundColor Red
Write-Host "  [FAIL] Complex inheritance hierarchies" -ForegroundColor Red
Write-Host "  [FAIL] Cross-version compatibility (PS 3/4)" -ForegroundColor Red
Write-Host "  [FAIL] Module development (reloading issues)" -ForegroundColor Red
Write-Host "  [FAIL] Serialization-heavy scenarios" -ForegroundColor Red
Write-Host "  [FAIL] Performance-critical code" -ForegroundColor Red

Write-Host "`nBETTER ALTERNATIVES:" -ForegroundColor Yellow
Write-Host "  1. PSCustomObject with methods (next demo)" -ForegroundColor Yellow
Write-Host "  2. Module-based functions (more reliable)" -ForegroundColor Yellow
Write-Host "  3. Hashtables with ScriptBlocks" -ForegroundColor Yellow