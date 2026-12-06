# 03a-recover-journal-images.ps1
# Recovers missing Journal images from the Heptabase backup export.
#
# Why name matching does not work: Heptabase renumbers "image N.png" on every export
# (the same picture is image 56 in the vault and image 57 in the backup). So this maps by
# POSITION: the Nth image reference in the vault's Journal note for a date is matched to the
# Nth image reference in the backup's Journal note for the same date.
#
# Copies from the backup (read only) into the WORKING COPY, using the file name the vault note
# already links to, so the existing link resolves with no text change.
# Default is a DRY RUN. Add -Apply to actually copy.
#   powershell -ExecutionPolicy Bypass -File .\03a-recover-journal-images.ps1
#   powershell -ExecutionPolicy Bypass -File .\03a-recover-journal-images.ps1 -Apply
#
# Skips any date where the number of image references differs between the two notes (reported).
# Run BEFORE 03 (or re-run 03 afterwards to refresh the missing-images report).

param([switch]$Apply)

$backupJ = "E:\My Drive\Resources\Heptabase\20261205\Heptabase-Data-Backup-2026-12-05T18-49-34-465Z\Journal"
$workJ   = "C:\Users\dasco\Documents\clocs-work\Journal"
$logs    = "C:\Users\dasco\Documents\heptabase-migration\logs"
$state   = "C:\Users\dasco\Documents\clocs-work-parked\state.txt"

if (-not (Test-Path $backupJ)) { throw "Backup Journal folder not found: $backupJ" }
if (-not (Test-Path $workJ))   { throw "Working copy Journal folder not found: $workJ" }
New-Item -ItemType Directory -Force $logs | Out-Null

function Get-AssetRefs($notePath) {
    $text = [IO.File]::ReadAllText($notePath)
    $out = @()
    foreach ($m in [regex]::Matches($text, '!\[[^\]]*\]\(([^)]*-assets/[^)]+)\)')) {
        $t = [Uri]::UnescapeDataString($m.Groups[1].Value)
        $out += $t.Substring($t.LastIndexOf('/') + 1)
    }
    , $out
}

$report = @(); $planned = 0; $copied = 0; $mismatch = 0

Get-ChildItem $backupJ -Directory -Filter "*-assets" | ForEach-Object {
    $dir  = $_
    $date = $dir.Name -replace '-assets$',''
    $vNote = Join-Path $workJ "$date.md"
    $bNote = Join-Path $backupJ "$date.md"
    if (-not (Test-Path -LiteralPath $vNote)) { $report += "NO VAULT NOTE    $date"; return }
    if (-not (Test-Path -LiteralPath $bNote)) { $report += "NO BACKUP NOTE   $date"; return }

    $v = Get-AssetRefs $vNote
    $b = Get-AssetRefs $bNote
    $destDir = Join-Path $workJ "$date-assets"
    $needed = @($v | Where-Object { -not (Test-Path -LiteralPath (Join-Path $destDir $_)) })
    if ($needed.Count -eq 0) { return }

    if ($v.Count -ne $b.Count) {
        $mismatch++
        $report += "COUNT MISMATCH   $date  vault=$($v.Count) backup=$($b.Count)  (skipped)"
        return
    }
    for ($i = 0; $i -lt $v.Count; $i++) {
        $dest = Join-Path $destDir $v[$i]
        if (Test-Path -LiteralPath $dest) { continue }
        $src = Join-Path $dir.FullName $b[$i]
        if (-not (Test-Path -LiteralPath $src)) { $report += "SOURCE MISSING   $date  $($b[$i])"; continue }
        $planned++
        $report += "MAP              $date  $($v[$i])  <-  $($b[$i])"
        if ($Apply) {
            New-Item -ItemType Directory -Force $destDir | Out-Null
            Copy-Item -LiteralPath $src -Destination $dest
            $copied++
        }
    }
}

$mode = if ($Apply) { "APPLIED" } else { "DRY RUN" }
"$mode"
"Images matched: $planned"
"Images copied:  $copied"
"Dates skipped for count mismatch: $mismatch"
$report | Out-File (Join-Path $logs "journal-image-recovery.txt")
"Report: $(Join-Path $logs 'journal-image-recovery.txt')"

if ($Apply) { Add-Content $state ("03a-recover-journal-images applied {0}: copied {1}, mismatches {2}" -f (Get-Date -Format s), $copied, $mismatch) }
