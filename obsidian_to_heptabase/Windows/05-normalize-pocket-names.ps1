<#
05-normalize-pocket-names.ps1

Why: every Pocket conversation folder holds summary.md, transcript.md, mindmap.md and
action-items.md. Heptabase titles a card by its filename, so the import creates hundreds of
cards all titled "summary" and cannot resolve links like
[[Pocket/Conversations/2026-12-01/Some Title/summary]].

What it does (on the WORK COPY only, never the live vault):
  1. Renames each of those four files to  "<date> <conversation folder> - <kind>.md"
     (date taken from the parent date folder when it looks like yyyy-MM-dd).
  2. Rewrites [[wikilinks]] in every note that point at the old names, keeping #heading and |alias.
  3. Logs links that still mention Pocket/ but could not be resolved.
  4. Reports (does not delete) likely duplicate conversation folders ("Chat with X ..." vs "...").

Safe to run more than once. Dry run by default; add -Apply to change files.
Run it AFTER 01/02/02b/03 and BEFORE 04 (the zip). Do not robocopy again afterwards.

Usage:
  powershell -ExecutionPolicy Bypass -File 05-normalize-pocket-names.ps1          (dry run)
  powershell -ExecutionPolicy Bypass -File 05-normalize-pocket-names.ps1 -Apply
#>
param(
    [switch]$Apply,
    [string]$Work = 'C:\Users\dasco\Documents\clocs-work',
    [string]$Live = 'C:\Users\dasco\Documents\clocs'
)
$ErrorActionPreference = 'Stop'

if ($Work.TrimEnd('\') -ieq $Live.TrimEnd('\')) { throw 'Refusing to run on the live vault.' }
if (-not (Test-Path -LiteralPath $Work)) { throw "Work copy not found: $Work" }
$pocketRoot = Join-Path $Work 'Pocket'
if (-not (Test-Path -LiteralPath $pocketRoot)) { throw "No Pocket folder in $Work" }

$logs = Join-Path $PSScriptRoot 'logs'
if (-not (Test-Path -LiteralPath $logs)) { New-Item -ItemType Directory -Path $logs | Out-Null }
$utf8 = New-Object System.Text.UTF8Encoding($false)

$kinds = @('summary', 'transcript', 'mindmap', 'action-items')

# ---- existing note names (case-insensitive) so new names never collide ----
Write-Host 'Indexing existing note names...'
$taken = @{}
Get-ChildItem -LiteralPath $Work -Recurse -File -Filter *.md | ForEach-Object {
    $taken[$_.BaseName.ToLowerInvariant()] = $true
}

# ---- build the rename plan ----
$pocketFiles = Get-ChildItem -LiteralPath $pocketRoot -Recurse -File -Filter *.md |
    Where-Object { $kinds -contains $_.BaseName }

$plan = New-Object System.Collections.ArrayList
$fullMap = @{}      # 'pocket/conversations/2026-12-01/title/summary' -> new base name
$suffixMap = @{}    # 'title/summary' or 'date/title/summary' -> @(new base names)

foreach ($f in $pocketFiles) {
    $convoDir = $f.Directory
    $convo = $convoDir.Name
    $dateName = if ($convoDir.Parent) { $convoDir.Parent.Name } else { '' }
    $prefix = ''
    if ($dateName -match '^\d{4}-\d{2}-\d{2}$') { $prefix = "$dateName " }
    # keep the full path under the classic 260-char Windows limit (the title is now repeated in the filename)
    $room = 250 - ($f.DirectoryName.Length + 1) - 3          # 3 = ".md"
    $convoMax = $room - $prefix.Length - 3 - $f.BaseName.Length   # 3 = " - "
    $convoShort = $convo
    if ($convoMax -ge 20 -and $convo.Length -gt $convoMax) { $convoShort = $convo.Substring(0, $convoMax).TrimEnd() }
    $newBase = "$prefix$convoShort - $($f.BaseName)"
    $newBase = ($newBase -replace '[\\/:*?"<>|]', ' ').Trim()

    $candidate = $newBase
    $n = 2
    while ($taken.ContainsKey($candidate.ToLowerInvariant())) {
        $candidate = "$newBase ($n)"
        $n++
    }
    $taken[$candidate.ToLowerInvariant()] = $true

    $rel = $f.FullName.Substring($Work.TrimEnd('\').Length + 1) -replace '\\', '/'
    $relKey = ($rel -replace '\.md$', '').ToLowerInvariant()
    $fullMap[$relKey] = $candidate

    $s1 = ("$convo/$($f.BaseName)").ToLowerInvariant()
    $s2 = if ($prefix) { ("$dateName/$convo/$($f.BaseName)").ToLowerInvariant() } else { $null }
    foreach ($s in @($s1, $s2)) {
        if ($s) {
            if (-not $suffixMap.ContainsKey($s)) { $suffixMap[$s] = @() }
            $suffixMap[$s] += $candidate
        }
    }

    [void]$plan.Add([pscustomobject]@{ Old = $f.FullName; New = $candidate + '.md'; Dir = $f.DirectoryName })
}

Write-Host ("Pocket files to rename: {0}" -f $plan.Count)

# ---- resolve a link target (as written inside [[ ]]) to a new base name, or $null ----
function Resolve-Target([string]$t) {
    $k = $t.Trim().Replace('\', '/').TrimStart('/')
    $k = ($k -replace '\.md$', '').ToLowerInvariant()
    if ($fullMap.ContainsKey($k)) { return $fullMap[$k] }
    if ($suffixMap.ContainsKey($k) -and $suffixMap[$k].Count -eq 1) { return $suffixMap[$k][0] }
    # path written with extra leading folders, e.g. 'Pocket/Conversations/..' already covered by fullMap.
    return $null
}

# ---- pass 1: rewrite links in every note ----
$linkPattern = '\[\[([^\[\]|#]+)(#[^\[\]|]*)?(\|[^\[\]]*)?\]\]'
$script:rewrites = 0
$notesChanged = 0
$sample = New-Object System.Collections.ArrayList
$unresolved = New-Object System.Collections.ArrayList

$evaluator = [System.Text.RegularExpressions.MatchEvaluator]{
    param($m)
    $target = $m.Groups[1].Value
    $new = Resolve-Target $target
    if ($null -eq $new) {
        if ($target -match '(?i)pocket/') { [void]$script:unresolvedList.Add($m.Value) }
        return $m.Value
    }
    $script:rewrites++
    $out = '[[' + $new + $m.Groups[2].Value + $m.Groups[3].Value + ']]'
    if ($script:sampleList.Count -lt 15) { [void]$script:sampleList.Add("$($m.Value)  ->  $out") }
    return $out
}
$script:unresolvedList = $unresolved
$script:sampleList = $sample

Write-Host 'Scanning notes for links...'
Get-ChildItem -LiteralPath $Work -Recurse -File -Filter *.md | ForEach-Object {
    $text = [System.IO.File]::ReadAllText($_.FullName, [System.Text.Encoding]::UTF8)
    if (-not $text.Contains('[[')) { return }
    $before = $script:rewrites
    $newText = [regex]::Replace($text, $linkPattern, $evaluator)
    if ($script:rewrites -ne $before) {
        $notesChanged++
        if ($Apply) { [System.IO.File]::WriteAllText($_.FullName, $newText, $utf8) }
    }
}

# ---- pass 2: rename files ----
$renamed = 0
if ($Apply) {
    foreach ($p in $plan) {
        if (Test-Path -LiteralPath $p.Old) {
            Rename-Item -LiteralPath $p.Old -NewName $p.New
            $renamed++
        }
    }
}

# ---- duplicate-folder report (informational only) ----
$dupes = New-Object System.Collections.ArrayList
Get-ChildItem -LiteralPath (Join-Path $pocketRoot 'Conversations') -Directory -ErrorAction SilentlyContinue | ForEach-Object {
    $dateDir = $_
    $convos = @(Get-ChildItem -LiteralPath $dateDir.FullName -Directory)
    foreach ($a in $convos) {
        foreach ($b in $convos) {
            if ($a.Name.Length -gt $b.Name.Length -and $a.Name.EndsWith($b.Name)) {
                [void]$dupes.Add("$($dateDir.Name): '$($a.Name)'  looks like a copy of  '$($b.Name)'")
            }
        }
    }
}

# ---- logs ----
$plan | ForEach-Object { [pscustomobject]@{ Old = $_.Old; New = (Join-Path $_.Dir $_.New) } } |
    Export-Csv -LiteralPath (Join-Path $logs 'pocket-rename-plan.csv') -NoTypeInformation -Encoding UTF8
$unresolved | Select-Object -Unique | Set-Content -LiteralPath (Join-Path $logs 'pocket-unresolved-links.txt') -Encoding UTF8
$dupes | Set-Content -LiteralPath (Join-Path $logs 'pocket-duplicate-folders.txt') -Encoding UTF8

Write-Host ''
Write-Host ('Mode:                       ' + $(if ($Apply) { 'APPLY' } else { 'DRY RUN (nothing changed)' }))
Write-Host ("Files to rename / renamed:  {0} / {1}" -f $plan.Count, $renamed)
Write-Host ("Links rewritten:            {0} in {1} notes" -f $script:rewrites, $notesChanged)
Write-Host ("Unresolved Pocket/ links:   {0} distinct (logs\pocket-unresolved-links.txt)" -f ($unresolved | Select-Object -Unique).Count)
Write-Host ("Likely duplicate folders:   {0} (logs\pocket-duplicate-folders.txt, not touched)" -f $dupes.Count)
if ($sample.Count -gt 0) {
    Write-Host ''
    Write-Host 'Sample link rewrites:'
    $sample | ForEach-Object { Write-Host "  $_" }
}
if (-not $Apply) { Write-Host ''; Write-Host 'Looks right? Re-run with -Apply.' }
