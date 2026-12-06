# 04-zip-for-heptabase.ps1
# Zips the working copy with 7-Zip using the settings Heptabase's docs ask for
# (zip format, UTF-8 filenames). The zip root folder is the working copy's folder name.
#
# UNTESTED: the command-line switch for the docs' "cu=on" parameter is -mcu=on.
# If 7-Zip rejects it, use the 7-Zip GUI instead: Add to archive, format zip, Parameters: cu=on.

$work     = "C:\Users\dasco\Documents\clocs-work"
$zip      = "C:\Users\dasco\Documents\clocs-work.zip"
$sevenZip = "C:\Program Files\7-Zip\7z.exe"
$state    = "C:\Users\dasco\Documents\clocs-work-parked\state.txt"

if (-not (Test-Path $sevenZip)) { throw "7-Zip not found at $sevenZip" }
if (-not (Test-Path $work))     { throw "Not found: $work" }
if (Test-Path $zip)             { throw "$zip already exists. Delete or rename it first." }

if (-not (Test-Path $state)) {
    Write-Host "WARNING: no state file. Scripts 02 and 03 may not have run." -ForegroundColor Yellow
} else {
    Write-Host "State so far:" -ForegroundColor Cyan
    Get-Content $state
}
$answer = Read-Host "Zip now? Type YES to continue"
if ($answer -cne "YES") { "Aborted."; return }

& $sevenZip a -tzip -mcu=on $zip $work
if ($LASTEXITCODE -ne 0) { Write-Host "7-Zip exit code $LASTEXITCODE" -ForegroundColor Red; return }

Add-Content $state ("04-zip ran {0}: {1}" -f (Get-Date -Format s), $zip)
"{0:N0} MB written to $zip" -f ((Get-Item $zip).Length / 1MB)
