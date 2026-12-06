# 02b-restore-substantive-hepta.ps1
# Run AFTER 02 and BEFORE 03. Works on the WORKING COPY only. Nothing is deleted.
#
# Why: 02 parked any hepta copy that was no larger than its same-named counterpart.
# Bigger does not mean better (a counterpart can be bloated, e.g. OCR text), so this
# brings substantive parked copies back.
#
#  A) Parked hepta copies >= $restoreMin bytes are moved back into hepta-20240513\Card Library.
#  B) Hepta copies still in place that have a counterpart (the review list from 02):
#       - smaller than $reviewMin bytes  -> parked (title-only stubs)
#       - otherwise stay.
# If a returning/staying hepta copy has EXACTLY the same name as its counterpart
# (ignoring case), it gets the suffix " (heptabase 2024)" so the two cards do not collide.
# Copies whose names differ only by punctuation keep their original name, so existing
# [[links]] to them still resolve.

$work       = "C:\Users\dasco\Documents\clocs-work"
$hepta      = "$work\hepta-20240513"
$cards      = "$hepta\Card Library"
$parkRoot   = "C:\Users\dasco\Documents\clocs-work-parked"
$park       = Join-Path $parkRoot "hepta-stubs"
$logs       = "C:\Users\dasco\Documents\heptabase-migration\logs"
$state      = Join-Path $parkRoot "state.txt"
$restoreMin = 200
$reviewMin  = 100
$suffix     = " (heptabase 2024)"

if ($work.TrimEnd('\') -ieq "C:\Users\dasco\Documents\clocs") { throw "Refusing to run on the live vault" }
if (-not (Test-Path $park))  { throw "Not found: $park (run 02-park-hepta-stubs.ps1 first)" }
if (-not (Test-Path $cards)) { throw "Not found: $cards" }
if ((Test-Path $state) -and ((Get-Content $state -Raw) -match "03-convert")) { throw "03 has already run; do not run 02b after it." }
New-Item -ItemType Directory -Force $logs | Out-Null

function Norm($s) { $s.ToLower() -replace '[^\p{L}\p{N}]','' }

$other = @{}
Get-ChildItem $work -Recurse -File -Filter *.md | Where-Object { $_.FullName -notlike "$hepta*" } | ForEach-Object {
    $k = Norm $_.BaseName
    if (-not $other.ContainsKey($k) -or $_.Length -gt $other[$k].Length) { $other[$k] = $_ }
}

$log = @(); $restored = 0; $renamed = 0; $parkedMore = 0

# A) restore substantive parked copies
Get-ChildItem $park -File -Filter *.md | Where-Object { $_.Length -ge $restoreMin } | ForEach-Object {
    $orig = $_.Name -replace '^\d+_',''
    $base = [IO.Path]::GetFileNameWithoutExtension($orig)
    $o = $other[(Norm $base)]
    $newBase = $base
    if ($o -and ($o.BaseName -ieq $base)) { $newBase = $base + $suffix }
    $dest = Join-Path $cards ($newBase + ".md")
    if (Test-Path -LiteralPath $dest) { $dest = Join-Path $cards ($base + $suffix + " 2.md") }
    Move-Item -LiteralPath $_.FullName -Destination $dest
    $restored++
    $log += ("RESTORED  {0,7} B  {1}  ->  {2}" -f $_.Length, $orig, (Split-Path $dest -Leaf))
}

# B) hepta copies still in place that have a counterpart
Get-ChildItem $hepta -Recurse -File -Filter *.md | ForEach-Object {
    $o = $other[(Norm $_.BaseName)]
    if (-not $o) { return }
    if ($_.Name.EndsWith($suffix + ".md")) { return }
    if ($_.Length -lt $reviewMin) {
        Move-Item -LiteralPath $_.FullName -Destination (Join-Path $park ("r{0}_{1}" -f $parkedMore, $_.Name))
        $parkedMore++
        $log += ("PARKED    {0,7} B  {1}" -f $_.Length, $_.Name)
    } elseif ($o.BaseName -ieq $_.BaseName) {
        $newName = $_.BaseName + $suffix + ".md"
        Rename-Item -LiteralPath $_.FullName -NewName $newName
        $renamed++
        $log += ("RENAMED   {0,7} B  {1}  ->  {2}" -f $_.Length, $_.Name, $newName)
    }
}

"Restored from parked: $restored"
"Renamed (exact-name collisions): $renamed"
"Additional stubs parked: $parkedMore"
$log | Out-File (Join-Path $logs "hepta-restore.txt")
"Log: $(Join-Path $logs 'hepta-restore.txt')"

Add-Content $state ("02b-restore-substantive-hepta ran {0}: restored {1}, renamed {2}, parked {3}" -f (Get-Date -Format s), $restored, $renamed, $parkedMore)
