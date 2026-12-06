# 02-park-hepta-stubs.ps1
# In the WORKING COPY only: when a note in hepta-20240513 has a same-named
# counterpart elsewhere and is no larger than it, move the hepta copy out to a
# parked folder (outside the zip). Nothing is deleted. The live vault is untouched.
# Hepta copies that are LARGER than their counterpart stay put and are listed for review.

$work     = "C:\Users\dasco\Documents\clocs-work"
$hepta    = "$work\hepta-20240513"
$parkRoot = "C:\Users\dasco\Documents\clocs-work-parked"
$park     = Join-Path $parkRoot "hepta-stubs"
$logs     = "C:\Users\dasco\Documents\heptabase-migration\logs"
$state    = Join-Path $parkRoot "state.txt"

if ($work.TrimEnd('\') -ieq "C:\Users\dasco\Documents\clocs") { throw "Refusing to run on the live vault" }
if (-not (Test-Path $hepta)) { throw "Not found: $hepta (did 01-refresh-work-copy run?)" }

New-Item -ItemType Directory -Force $park | Out-Null
New-Item -ItemType Directory -Force $logs | Out-Null

function Norm($s) { $s.ToLower() -replace '[^\p{L}\p{N}]','' }

# Index of every note OUTSIDE the hepta folder (keep the largest per normalized name)
$other = @{}
Get-ChildItem $work -Recurse -File -Filter *.md | Where-Object { $_.FullName -notlike "$hepta*" } | ForEach-Object {
    $k = Norm $_.BaseName
    if (-not $other.ContainsKey($k) -or $_.Length -gt $other[$k].Length) { $other[$k] = $_ }
}

$parked = 0
$review = @()
Get-ChildItem $hepta -Recurse -File -Filter *.md | ForEach-Object {
    $o = $other[(Norm $_.BaseName)]
    if ($o) {
        if ($_.Length -le $o.Length) {
            Move-Item -LiteralPath $_.FullName -Destination (Join-Path $park ("{0}_{1}" -f $parked, $_.Name))
            $parked++
        } else {
            $review += ("{0}  ({1} B)  vs  {2}  ({3} B)" -f $_.FullName, $_.Length, $o.FullName, $o.Length)
        }
    }
}

"Parked hepta copies: $parked"
"Hepta copies LARGER than their counterpart (kept, review): $($review.Count)"
$review | Out-File (Join-Path $logs "hepta-review.txt")
"Review list: $(Join-Path $logs 'hepta-review.txt')"

Add-Content $state ("02-park-hepta-stubs ran {0}: parked {1}, review {2}" -f (Get-Date -Format s), $parked, $review.Count)
