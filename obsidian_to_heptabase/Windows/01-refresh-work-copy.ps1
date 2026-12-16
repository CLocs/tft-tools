# 01-refresh-work-copy.ps1
# Copies new/changed files from the LIVE vault into the working copy.
# Reads the live vault. Writes only to the working copy. Deletes nothing.
#
# Run this BEFORE 02 and 03. Running it again afterwards would copy the parked
# stubs back and overwrite converted notes, so it refuses once 02 or 03 has run.

param([switch]$Force)

$live     = "C:\Users\dasco\Documents\clocs"
$work     = "C:\Users\dasco\Documents\clocs-work"
$parkRoot = "C:\Users\dasco\Documents\clocs-work-parked"   # outside the zip
$state    = Join-Path $parkRoot "state.txt"

if ((Test-Path $state) -and -not $Force) {
    Write-Host "State file found at $state :" -ForegroundColor Yellow
    Get-Content $state
    Write-Host "Scripts 02/03 have already changed the working copy. Refreshing now would undo them." -ForegroundColor Yellow
    Write-Host "To start over: delete $parkRoot and $work, re-run this script, then run 02 and 03 again." -ForegroundColor Yellow
    Write-Host "Or re-run with -Force if you know what you are doing." -ForegroundColor Yellow
    return
}

robocopy $live $work /E /XD ".opencode" ".trash" ".git" ".claude" ".agents" ".copilot" ".obsidian"

# robocopy exit codes 0-7 mean success; 8 and above mean errors
if ($LASTEXITCODE -ge 8) {
    Write-Host "robocopy reported errors (exit $LASTEXITCODE)" -ForegroundColor Red
} else {
    Write-Host "Refresh done (robocopy exit $LASTEXITCODE)." -ForegroundColor Green
}
