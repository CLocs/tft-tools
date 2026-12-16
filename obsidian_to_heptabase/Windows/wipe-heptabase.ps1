<#
.SYNOPSIS
    Wipes all cards, journal contents, whiteboards, and tags from the active Heptabase Space via the Heptabase CLI.
#>

$ErrorActionPreference = "Stop"

# Ensure Heptabase CLI is on PATH for this session
$heptaBin = "$env:USERPROFILE\.heptabase\bin"
if ((Test-Path $heptaBin) -and ($env:Path -notlike "*$heptaBin*")) {
    $env:Path += ";$heptaBin"
}

try {
    $ver = heptabase --version 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) { throw $ver }
    Write-Host "Connected to Heptabase CLI v$($ver.Trim())" -ForegroundColor Cyan
} catch {
    Write-Host "Error: Heptabase CLI is not reachable. Make sure the Heptabase desktop app is running with CLI enabled." -ForegroundColor Red
    exit 1
}

Write-Host "`nWARNING: This will trash ALL cards & whiteboards, clear ALL journal entries, and permanently delete ALL tags." -ForegroundColor Yellow
$confirm = Read-Host "Type 'WIPE' to continue"
if ($confirm -cne "WIPE") {
    Write-Host "Aborted. Nothing was modified." -ForegroundColor Gray
    exit 0
}

$overallStart = Get-Date

# ==============================================================================
# 1. TRASH ALL NON-JOURNAL CARDS
# ==============================================================================
Write-Host "`n[1/4] Trashing all non-journal cards..." -ForegroundColor Cyan
$batchSize = 100
$offset = 0
$totalTrashed = 0

while ($true) {
    $raw = heptabase card list --limit $batchSize --offset $offset 2>&1 | Out-String
    $data = $raw | ConvertFrom-Json

    if (-not $data.results -or $data.results.Count -eq 0) { break }

    $trashable = @($data.results | Where-Object { $_.objectType -ne "journal" })
    $skippedJournals = $data.results.Count - $trashable.Count

    if ($trashable.Count -gt 0) {
        $ids = @($trashable | ForEach-Object { $_.id })
        Write-Host "  Trashing $($ids.Count) cards (Remaining in library: $($data.total))..."
        $trashOut = & heptabase card trash @ids 2>&1 | Out-String
        if ($LASTEXITCODE -ne 0) {
            Write-Host "  Card trash failed: $trashOut" -ForegroundColor Red
            exit 1
        }
        $totalTrashed += $ids.Count
    }

    $offset += $skippedJournals
    if ($data.results.Count -lt $batchSize -and $trashable.Count -eq 0) { break }
}
Write-Host "  -> Moved $totalTrashed cards to Trash." -ForegroundColor Green

# ==============================================================================
# 2. CLEAR ALL JOURNAL ENTRIES (PARALLEL + BOM-FREE UTF-8)
# ==============================================================================
Write-Host "`n[2/4] Clearing all journal entries..." -ForegroundColor Cyan
$emptyDoc = '{"type":"doc","content":[{"type":"paragraph","attrs":{"id":null}}]}'
$emptyJsonPath = "$env:TEMP\hepta-empty-doc.json"
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($emptyJsonPath, $emptyDoc, $utf8NoBom)

$dates = [System.Collections.Generic.List[string]]::new()
$offset = 0
$limit = 100

while ($true) {
    $raw = heptabase card list --limit $limit --offset $offset 2>&1 | Out-String
    $data = $raw | ConvertFrom-Json
    if (-not $data.results -or $data.results.Count -eq 0) { break }

    foreach ($item in $data.results) {
        if ($item.objectType -eq "journal") {
            try {
                $dates.Add([datetime]::Parse($item.title.Trim()).ToString("yyyy-MM-dd"))
            } catch {}
        }
        $offset++
    }
    if ($data.results.Count -lt $limit) { break }
}

$workerCount = 6
$totalDates = $dates.Count
Write-Host "  Found $totalDates journal dates. Processing in parallel ($workerCount workers)..."

for ($i = 0; $i -lt $totalDates; $i += $workerCount) {
    $chunk = $dates[$i..([Math]::Min($i + $workerCount - 1, $totalDates - 1))]
    $jobs = foreach ($d in $chunk) {
        Start-Job -ScriptBlock {
            param($date, $jsonPath, $binDir)
            if ((Test-Path $binDir) -and ($env:Path -notlike "*$binDir*")) {
                $env:Path += ";$binDir"
            }
            $jRaw = heptabase journal read $date 2>&1 | Out-String
            try {
                $jData = $jRaw | ConvertFrom-Json -ErrorAction Stop
                $parsed = $jData.content | ConvertFrom-Json
                if ($parsed.content.Count -eq 1 -and -not $parsed.content[0].content) {
                    return $null
                }
                $saveOut = & heptabase journal save $date --content-md5 $jData.contentMd5 --content-file $jsonPath 2>&1 | Out-String
                if ($LASTEXITCODE -eq 0) { return "  Cleared: $date" }
                return "  Failed ($date): $saveOut"
            } catch {
                return "  Error ($date): $jRaw"
            }
        } -ArgumentList $d, $emptyJsonPath, $heptaBin
    }

    $results = $jobs | Wait-Job | Receive-Job
    $jobs | Remove-Job
    $results | Where-Object { $_ } | ForEach-Object { Write-Host $_ }
}

Remove-Item $emptyJsonPath -ErrorAction SilentlyContinue
Write-Host "  -> Processed all $totalDates journal dates." -ForegroundColor Green

# ==============================================================================
# 3. TRASH ALL WHITEBOARDS
# ==============================================================================
Write-Host "`n[3/4] Trashing all whiteboards..." -ForegroundColor Cyan
$trashedBoards = 0

while ($true) {
    $raw = heptabase whiteboard list --limit 100 2>&1 | Out-String
    $data = $raw | ConvertFrom-Json

    if (-not $data.whiteboards -or $data.whiteboards.Count -eq 0) { break }

    $ids = @($data.whiteboards | ForEach-Object { $_.id })
    Write-Host "  Trashing $($ids.Count) whiteboards (Remaining: $($data.total))..."
    $trashOut = & heptabase whiteboard trash @ids 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) {
        Write-Host "  Whiteboard trash failed: $trashOut" -ForegroundColor Red
        exit 1
    }
    $trashedBoards += $ids.Count
}
Write-Host "  -> Moved $trashedBoards whiteboards to Trash." -ForegroundColor Green

# ==============================================================================
# 4. DELETE ALL TAGS & TAG DATABASES
# ==============================================================================
Write-Host "`n[4/4] Deleting all tags and tag databases..." -ForegroundColor Cyan
$deletedTags = 0

while ($true) {
    $raw = heptabase tag list --limit 50 2>&1 | Out-String
    $data = $raw | ConvertFrom-Json

    $matches = [regex]::Matches($data.content, '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}')
    $tagIds = @($matches | ForEach-Object { $_.Value } | Select-Object -Unique)

    if ($tagIds.Count -eq 0) { break }

    $deletedAny = $false
    foreach ($id in $tagIds) {
        & heptabase tag delete $id 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) {
            $deletedTags++
            $deletedAny = $true
        }
    }

    if (-not $deletedAny) { break }
}
Write-Host "  -> Deleted $deletedTags tags." -ForegroundColor Green

# ==============================================================================
# SUMMARY
# ==============================================================================
$totalElapsed = (Get-Date) - $overallStart
Write-Host "`nALL DONE in $($totalElapsed.ToString('mm\:ss'))!" -ForegroundColor Green
Write-Host "Final manual step: Open Trash in Heptabase (Ctrl + K -> Trash) and click 'Empty Trash'." -ForegroundColor Yellow
