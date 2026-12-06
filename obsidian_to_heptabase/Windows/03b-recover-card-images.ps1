# 03b-recover-card-images.ps1
# Recovers missing images for NON-Journal notes (hepta cards, whiteboards, and anything else
# whose image links point into a "<name>-assets" folder) from the Heptabase backup export.
#
# Rule: a vault link like ./Jay%20and%20Kevin%20Hart-assets/image%2012.png that does not resolve is
# looked up by the SAME assets-folder name and file name inside the backup's Card Library,
# Whiteboard and Highlight folders. This worked on the cases checked by eye (CS2 Smokes image 49,
# Warranty Scene image 12). The link may name another card's assets folder; that is fine.
#
# Journal notes are skipped on purpose: the backup renumbers journal images, so name matching would
# attach the wrong picture there. Use 03a for Journal.
#
# Copies from the backup (read only) into the WORKING COPY at the exact path the note already links
# to, so no text changes are needed. Default is a DRY RUN; add -Apply to copy.
#   powershell -ExecutionPolicy Bypass -File .\03b-recover-card-images.ps1
#   powershell -ExecutionPolicy Bypass -File .\03b-recover-card-images.ps1 -Apply
# Spot-check a few recovered images against their notes after applying.

param([switch]$Apply)

$backup   = "E:\My Drive\Resources\Heptabase\20261205\Heptabase-Data-Backup-2026-12-05T18-49-34-465Z"
$searchIn = @("Card Library", "Whiteboard", "Highlight")
$work     = "C:\Users\dasco\Documents\clocs-work"
$logs     = "C:\Users\dasco\Documents\heptabase-migration\logs"
$state    = "C:\Users\dasco\Documents\clocs-work-parked\state.txt"

if ($work.TrimEnd('\') -ieq "C:\Users\dasco\Documents\clocs") { throw "Refusing to run on the live vault" }
if (-not (Test-Path $backup)) { throw "Backup folder not found: $backup" }
if (-not (Test-Path $work))   { throw "Working copy not found: $work" }
New-Item -ItemType Directory -Force $logs | Out-Null

$report = @(); $planned = 0; $copied = 0; $notFound = 0; $ambiguous = 0

Get-ChildItem $work -Recurse -File -Filter *.md | ForEach-Object {
    $note = $_
    $rel = $note.FullName.Substring($work.Length + 1)
    if ($rel -match '^Journal\\') { return }

    $text = [IO.File]::ReadAllText($note.FullName)
    foreach ($m in [regex]::Matches($text, '!\[[^\]]*\]\(([^)]*-assets/[^)]+)\)')) {
        $tgt = [Uri]::UnescapeDataString($m.Groups[1].Value).Replace('/', '\')
        $dest = $null
        try { $dest = [IO.Path]::GetFullPath((Join-Path $note.DirectoryName $tgt)) } catch { continue }
        if (Test-Path -LiteralPath $dest) { continue }

        $parts  = $tgt.Split('\')
        $leaf   = $parts[$parts.Count - 1]
        $assets = if ($parts.Count -ge 2) { $parts[$parts.Count - 2] } else { "" }
        if ($assets -notlike '*-assets') { continue }

        $found = @()
        foreach ($s in $searchIn) {
            $cand = Join-Path (Join-Path (Join-Path $backup $s) $assets) $leaf
            if (Test-Path -LiteralPath $cand) { $found += $cand }
        }

        if ($found.Count -eq 1) {
            $planned++
            $report += "COPY          $rel  :: $assets\$leaf"
            if ($Apply) {
                New-Item -ItemType Directory -Force (Split-Path $dest) | Out-Null
                Copy-Item -LiteralPath $found[0] -Destination $dest
                $copied++
            }
        } elseif ($found.Count -gt 1) {
            $ambiguous++
            $report += "AMBIGUOUS     $rel  :: $assets\$leaf  ($($found.Count) matches, skipped)"
        } else {
            $notFound++
            $report += "NOT IN BACKUP $rel  :: $assets\$leaf"
        }
    }
}

$mode = if ($Apply) { "APPLIED" } else { "DRY RUN" }
$mode
"Images matched: $planned"
"Images copied:  $copied"
"Not found in backup: $notFound | ambiguous: $ambiguous"
$report | Out-File (Join-Path $logs "card-image-recovery.txt")
"Report: $(Join-Path $logs 'card-image-recovery.txt')"

if ($Apply) { Add-Content $state ("03b-recover-card-images applied {0}: copied {1}, not found {2}, ambiguous {3}" -f (Get-Date -Format s), $copied, $notFound, $ambiguous) }
