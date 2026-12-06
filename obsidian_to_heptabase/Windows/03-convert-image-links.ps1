# 03-convert-image-links.ps1
# In the WORKING COPY only: rewrite image references so Heptabase's importer can resolve them.
#   Pass 1: ![[image.png]] and ![[image.png|344]]  ->  ![](relative/path/image.png)
#   Pass 2: ![alt](image.png) whose target does not resolve from the note's folder
#           (Obsidian finds attachments by name anywhere; Heptabase uses the relative path)
# Remote URLs (http/https/data) are left alone. Anything with no matching file is listed.
# Never run this on the live vault.
#
# Ran on the full work copy 2026-12-05 (see state.txt). Re-run after 03a/03b to refresh missing-images.txt.

$root  = "C:\Users\dasco\Documents\clocs-work"
$logs  = "C:\Users\dasco\Documents\heptabase-migration\logs"
$state = "C:\Users\dasco\Documents\clocs-work-parked\state.txt"

if ($root.TrimEnd('\') -ieq "C:\Users\dasco\Documents\clocs") { throw "Refusing to run on the live vault" }
if (-not (Test-Path $root)) { throw "Not found: $root" }
New-Item -ItemType Directory -Force $logs | Out-Null
New-Item -ItemType Directory -Force (Split-Path $state) | Out-Null

$imgExt = '\.(png|jpe?g|gif|webp|svg|bmp)$'
$index = @{}
$script:dupes = 0
Get-ChildItem $root -Recurse -File | Where-Object { $_.Name -match $imgExt } | ForEach-Object {
    $k = $_.Name.ToLower()
    if ($index.ContainsKey($k)) { $script:dupes++ } else { $index[$k] = $_.FullName }
}
$script:wiki = 0
$script:md = 0
$script:missing = @()
$notesChanged = 0
$utf8 = New-Object System.Text.UTF8Encoding($false)

# Safe leaf-name extraction: [IO.Path]::GetFileName throws on characters like ? * < > in Windows PowerShell
function Get-Leaf($p) {
    $i = [Math]::Max($p.LastIndexOf('\'), $p.LastIndexOf('/'))
    if ($i -ge 0) { $p.Substring($i + 1) } else { $p }
}

function Get-Rel($fromDir, $toFile) {
    $f = $fromDir.TrimEnd('\').Split('\'); $t = $toFile.Split('\'); $i = 0
    while ($i -lt $f.Count -and $i -lt $t.Count - 1 -and $f[$i] -ieq $t[$i]) { $i++ }
    $parts = @('..') * ($f.Count - $i) + $t[$i..($t.Count - 1)]
    ($parts | ForEach-Object { [Uri]::EscapeDataString($_).Replace('(','%28').Replace(')','%29') }) -join '/'
}

Get-ChildItem $root -Recurse -File -Filter *.md | ForEach-Object {
    $note = $_.FullName; $dir = $_.DirectoryName
    $text = [IO.File]::ReadAllText($note)

    # Pass 1: wikilink embeds
    $new = [regex]::Replace($text, '!\[\[([^\]|]+?)(?:\|[^\]]*)?\]\]', [Text.RegularExpressions.MatchEvaluator]{
        param($m)
        $leaf = Get-Leaf $m.Groups[1].Value.Trim()
        if ($leaf -notmatch $imgExt) { return $m.Value }
        $hit = $index[$leaf.ToLower()]
        if (-not $hit) { $script:missing += "$leaf  (in $note)"; return $m.Value }
        $script:wiki++
        return '![](' + (Get-Rel $dir $hit) + ')'
    })

    # Pass 2: markdown image links that do not resolve from the note's folder
    $new = [regex]::Replace($new, '!\[([^\]]*)\]\(([^)]+)\)', [Text.RegularExpressions.MatchEvaluator]{
        param($m)
        $tgt = $m.Groups[2].Value.Trim()
        if ($tgt -match '^(https?:|data:)') { return $m.Value }
        $dec = [Uri]::UnescapeDataString($tgt).Replace('/','\')
        $leaf = Get-Leaf $dec
        if ($leaf -notmatch $imgExt) { return $m.Value }
        $exists = $false
        try { $exists = Test-Path -LiteralPath (Join-Path $dir $dec) } catch {}
        if ($exists) { return $m.Value }
        $hit = $index[$leaf.ToLower()]
        if (-not $hit) { $script:missing += "$leaf  (in $note)"; return $m.Value }
        $script:md++
        return '![' + $m.Groups[1].Value + '](' + (Get-Rel $dir $hit) + ')'
    })

    if ($new -ne $text) { [IO.File]::WriteAllText($note, $new, $utf8); $notesChanged++ }
}

"Wikilink embeds converted: $script:wiki"
"Markdown image links repointed: $script:md"
"Notes changed: $notesChanged | duplicate image names: $script:dupes"
"Images with no matching file: $($script:missing.Count)"
$script:missing | Out-File (Join-Path $logs "missing-images.txt")
"Full list: $(Join-Path $logs 'missing-images.txt')"

Add-Content $state ("03-convert-image-links ran {0}: wiki {1}, md {2}, missing {3}" -f (Get-Date -Format s), $script:wiki, $script:md, $script:missing.Count)
