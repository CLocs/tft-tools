# tools/compare-hepta-to-vault.ps1
# READ-ONLY audit of the LIVE vault. Compares notes in hepta-20240513 against the rest
# of the vault by normalized name (case and punctuation ignored).
# Writes two files to the logs folder:
#   hepta-forks.csv  - hepta notes that have a same-named counterpart elsewhere
#   hepta-only.txt   - hepta notes with no counterpart anywhere else

$v     = "C:\Users\dasco\Documents\clocs"
$hepta = "$v\hepta-20240513"
$logs  = "C:\Users\dasco\Documents\heptabase-migration\logs"
New-Item -ItemType Directory -Force $logs | Out-Null

function Norm($s) { $s.ToLower() -replace '[^\p{L}\p{N}]','' }

$other = @{}
Get-ChildItem $v -Recurse -File -Filter *.md |
    Where-Object { $_.FullName -notlike "$hepta*" -and $_.FullName -notmatch '\\(node_modules|\.opencode|\.obsidian|\.git|\.trash)\\' } |
    ForEach-Object { $other[(Norm $_.BaseName)] = $_.FullName }

$both = @()
$only = @()
Get-ChildItem $hepta -Recurse -File -Filter *.md | ForEach-Object {
    $k = Norm $_.BaseName
    if ($other.ContainsKey($k)) { $both += [pscustomobject]@{ Hepta = $_.FullName; HeptaBytes = $_.Length; Vault = $other[$k] } }
    else { $only += $_.FullName }
}

"Hepta notes with a counterpart elsewhere: $($both.Count)"
"Hepta notes with NO counterpart:          $($only.Count)"
$both | Export-Csv (Join-Path $logs "hepta-forks.csv") -NoTypeInformation -Encoding UTF8
$only | Out-File (Join-Path $logs "hepta-only.txt") -Encoding UTF8
"Written to $logs"
