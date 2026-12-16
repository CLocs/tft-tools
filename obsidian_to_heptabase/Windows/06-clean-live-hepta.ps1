<#
06-clean-live-hepta.ps1

THE ONLY SCRIPT IN THIS KIT THAT CAN CHANGE THE LIVE VAULT. Use it only when you decide to.

Goal: tidy the old Heptabase export folder (hepta-20240513) inside the live Obsidian vault.
It compares each note there with a same-named note elsewhere in the vault by CONTENT (not just size)
and sorts every hepta note into one category:

  Auto-movable (a complete copy already exists elsewhere):
    Identical            same text as the counterpart (ignoring frontmatter, case, whitespace)
    SubsetOfCounterpart  everything in the hepta note already appears in the counterpart

  Needs your eyes (never moved automatically):
    HeptaRicher          hepta note contains the counterpart plus more
    Differs              each has text the other lacks
    Ambiguous            more than one same-named counterpart
    ReferencedByPath     another note links to it by its hepta path

  Left alone:
    EmptyStub            title-only note with a counterpart. KEPT on purpose (other notes may rely on it);
                         listed in logs\hepta-title-only-stubs-<stamp>.txt. You can still approve one with -Approved.
    UniqueToHepta        no counterpart anywhere (these are link targets and real notes)

Safety:
  * Dry run by default: it writes a report and changes NOTHING.
  * -Apply MOVES the auto-movable .md files (never deletes) into a quarantine folder OUTSIDE the vault,
    keeping their relative paths, and writes a manifest so -Restore can put them back.
  * Images and *-assets folders are never touched (other notes may find images by file name).
  * Refuses to -Apply while Obsidian is running.
  * Name-based [[wikilinks]] keep working: the counterpart still has the same name.

Usage:
  powershell -ExecutionPolicy Bypass -File 06-clean-live-hepta.ps1            (dry run, report only)
  powershell -ExecutionPolicy Bypass -File 06-clean-live-hepta.ps1 -Apply     (move auto-movable files)
  ... -Vault "C:\path\to\a-test-copy" -QuarantineRoot "C:\path\to\test-quarantine"   (rehearse on a copy)
  ... -DiffTool '"C:\Program Files\Beyond Compare 5\BCompare.exe"'                   (diff command column)
  ... -Approved "C:\path\approved.txt"   (also move hepta notes you reviewed/merged; one path per line)
  powershell -ExecutionPolicy Bypass -File 06-clean-live-hepta.ps1 -Restore "<manifest.csv>"
#>
param(
    [switch]$Apply,
    [string]$Restore,
    [string]$Vault = 'C:\Users\dasco\Documents\clocs',
    [string]$HeptaName = 'hepta-20240513',
    [string]$QuarantineRoot = 'C:\Users\dasco\Documents\clocs-quarantine',
    # Command used to build the DiffCommand column. Examples:
    #   'cursor --diff'
    #   '"C:\Program Files\Beyond Compare 5\BCompare.exe"'
    [string]$DiffTool = 'cursor --diff',
    # Optional text file, one full hepta path per line: notes YOU have reviewed or merged into their
    # counterpart and now approve for moving to quarantine (UniqueToHepta and ReferencedByPath notes are never moved).
    [string]$Approved
)
$ErrorActionPreference = 'Stop'

$logs = Join-Path $PSScriptRoot 'logs'
if (-not (Test-Path -LiteralPath $logs)) { New-Item -ItemType Directory -Path $logs | Out-Null }
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'

# ---------------- restore mode ----------------
if ($Restore) {
    if (-not (Test-Path -LiteralPath $Restore)) { throw "Manifest not found: $Restore" }
    $rows = @(Import-Csv -LiteralPath $Restore -Encoding UTF8)
    $n = 0
    foreach ($r in $rows) {
        if ((Test-Path -LiteralPath $r.Quarantined) -and -not (Test-Path -LiteralPath $r.Original)) {
            $dir = Split-Path -Parent $r.Original
            if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
            Move-Item -LiteralPath $r.Quarantined -Destination $r.Original
            $n++
        }
    }
    Write-Host ("Restored {0} of {1} files." -f $n, $rows.Count)
    return
}

# ---------------- setup ----------------
$vaultRoot = $Vault.TrimEnd('\')
$hepta = Join-Path $vaultRoot $HeptaName
if (-not (Test-Path -LiteralPath $hepta)) { throw "Not found: $hepta" }
$skipDirs = @('.obsidian', '.trash', '.git', '.claude', '.agents', '.copilot', '.opencode')

function Norm([string]$s) { $s.ToLowerInvariant() -replace '[^\p{L}\p{N}]', '' }
function NormText([string]$t) {
    $t = $t -replace '(?s)\A\uFEFF?---\r?\n.*?\r?\n---\r?\n', ''     # frontmatter
    $t = $t -replace '\A\s*#\s[^\r\n]*(\r?\n|\z)', ''                 # one leading H1
    ($t.ToLowerInvariant() -replace '\s+', ' ').Trim()
}
function LineSet([string]$t) {
    $s = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($l in ($t -split '\r?\n')) { $x = $l.Trim(); if ($x) { [void]$s.Add($x) } }
    , $s
}
function ReadText([string]$p) { [System.IO.File]::ReadAllText($p, [System.Text.Encoding]::UTF8) }

# ---------------- index notes outside the hepta folder ----------------
Write-Host 'Indexing the vault (read-only)...'
$others = Get-ChildItem -LiteralPath $vaultRoot -Recurse -File -Filter *.md | Where-Object {
    $p = $_.FullName
    if ($p.StartsWith($hepta + '\', [StringComparison]::OrdinalIgnoreCase)) { return $false }
    foreach ($d in $skipDirs) { if ($p -like "*\$d\*") { return $false } }
    $true
}
$byName = @{}
foreach ($o in $others) {
    $k = Norm $o.BaseName
    if (-not $byName.ContainsKey($k)) { $byName[$k] = New-Object System.Collections.ArrayList }
    [void]$byName[$k].Add($o)
}

# notes that link to a hepta note by its path
$refd = @{}
$hepEsc = [regex]::Escape($HeptaName)
foreach ($o in $others) {
    $t = ReadText $o.FullName
    if ($t.IndexOf($HeptaName, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
    foreach ($m in [regex]::Matches($t, $hepEsc + '[/\\][^\]\)\|#\r\n]+', 'IgnoreCase')) {
        $k = [uri]::UnescapeDataString($m.Value).Replace('\', '/') -replace '\.md$', ''
        $refd[$k.ToLowerInvariant()] = $true
    }
}

# ---------------- notes you have approved for moving (optional) ----------------
$approvedSet = @{}
if ($Approved) {
    if (-not (Test-Path -LiteralPath $Approved)) { throw "Approved file not found: $Approved" }
    foreach ($l in (Get-Content -LiteralPath $Approved -Encoding UTF8)) {
        $x = $l.Trim().Trim('"')
        if ($x) { $approvedSet[$x.ToLowerInvariant()] = $true }
    }
}

# ---------------- classify ----------------
Write-Host 'Comparing hepta notes with counterparts...'
$autoCats = @('Identical', 'SubsetOfCounterpart')   # EmptyStub is deliberately NOT here: title-only stubs are kept and logged
$rows = New-Object System.Collections.ArrayList
$heptaNotes = @(Get-ChildItem -LiteralPath $hepta -Recurse -File -Filter *.md)

foreach ($h in $heptaNotes) {
    $relH = $h.FullName.Substring($vaultRoot.Length + 1)
    $key = (($relH -replace '\\', '/') -replace '\.md$', '').ToLowerInvariant()
    $cands = $byName[(Norm $h.BaseName)]
    $cat = ''; $cp = $null; $onlyH = ''; $onlyC = ''; $candList = ''
    if ($cands -and $cands.Count -gt 1) { $candList = (@($cands | ForEach-Object { $_.FullName }) -join ' | ') }

    if ($refd.ContainsKey($key)) { $cat = 'ReferencedByPath'; if ($cands -and $cands.Count -eq 1) { $cp = $cands[0] } }
    elseif (-not $cands -or $cands.Count -eq 0) { $cat = 'UniqueToHepta' }
    elseif ($cands.Count -gt 1) { $cat = 'Ambiguous' }
    else {
        $cp = $cands[0]
        $ht = ReadText $h.FullName
        $ct = ReadText $cp.FullName
        $hn = NormText $ht
        $cn = NormText $ct
        if ($hn.Length -lt 3) { $cat = 'EmptyStub' }
        elseif ($hn -ceq $cn) { $cat = 'Identical' }
        elseif ($cn.Contains($hn)) { $cat = 'SubsetOfCounterpart' }
        elseif ($hn.Contains($cn)) { $cat = 'HeptaRicher' }
        else { $cat = 'Differs' }
        if ($cat -eq 'HeptaRicher' -or $cat -eq 'Differs') {
            $hs = LineSet $ht; $cs = LineSet $ct
            $onlyH = @($hs | Where-Object { -not $cs.Contains($_) }).Count
            $onlyC = @($cs | Where-Object { -not $hs.Contains($_) }).Count
        }
    }

    # path-linked notes stay in place, but still compare their content so you know which ones hold real text
    $relation = ''
    if ($cat -eq 'ReferencedByPath' -and $cp) {
        $ht = ReadText $h.FullName; $ct = ReadText $cp.FullName
        $hn = NormText $ht; $cn = NormText $ct
        if ($hn.Length -lt 3) { $relation = 'EmptyStub' }
        elseif ($hn -ceq $cn) { $relation = 'Identical' }
        elseif ($cn.Contains($hn)) { $relation = 'SubsetOfCounterpart' }
        elseif ($hn.Contains($cn)) { $relation = 'HeptaRicher' }
        else { $relation = 'Differs' }
        if ($relation -eq 'HeptaRicher' -or $relation -eq 'Differs') {
            $hs = LineSet $ht; $cs = LineSet $ct
            $onlyH = @($hs | Where-Object { -not $cs.Contains($_) }).Count
            $onlyC = @($cs | Where-Object { -not $hs.Contains($_) }).Count
        }
    }
    if ($cat -eq 'ReferencedByPath' -and -not $cp) { $relation = 'Ambiguous (several same-named notes)' }
    if (-not $relation) { $relation = $cat }

    # what -Apply will do with this note
    if ($autoCats -contains $cat) { $action = 'MOVE to quarantine' }
    elseif ($cat -eq 'EmptyStub') { $action = 'KEEP (title-only stub, logged)' }
    elseif ($cat -eq 'UniqueToHepta') { $action = 'KEEP (no counterpart)' }
    elseif ($cat -eq 'ReferencedByPath') { $action = 'KEEP (linked by its hepta path)' }
    elseif ($cat -eq 'Ambiguous') { $action = 'REVIEW (several same-named notes)' }
    else { $action = 'REVIEW (merge into counterpart, then approve)' }
    if ($approvedSet.ContainsKey($h.FullName.ToLowerInvariant()) -and $cat -ne 'UniqueToHepta' -and $cat -ne 'ReferencedByPath') {
        $action = 'MOVE to quarantine (approved by you)'
    }

    $diffCmd = ''
    if ($cp -and ($autoCats -notcontains $cat) -and $cat -ne 'UniqueToHepta' -and $cat -ne 'EmptyStub') {
        # left = counterpart (the note that STAYS, merge INTO this one), right = hepta copy
        $diffCmd = '{0} "{1}" "{2}"' -f $DiffTool, $cp.FullName, $h.FullName
    }
    [void]$rows.Add([pscustomobject]@{
        ScriptAction    = $action
        Category        = $cat
        ContentRelation = $relation
        HeptaPath       = $h.FullName
        CounterpartPath = if ($cp) { $cp.FullName } else { $candList }   # Ambiguous: all candidates, separated by ' | '
        HeptaBytes      = $h.Length
        CounterpartBytes = if ($cp) { $cp.Length } else { '' }
        HeptaModified   = $h.LastWriteTime.ToString('s')
        CounterpartModified = if ($cp) { $cp.LastWriteTime.ToString('s') } else { '' }
        LinesOnlyInHepta = $onlyH
        LinesOnlyInCounterpart = $onlyC
        DiffCommand     = $diffCmd
    })
}

$report = Join-Path $logs ("hepta-live-report-{0}.csv" -f $stamp)
$rows | Export-Csv -LiteralPath $report -NoTypeInformation -Encoding UTF8
$stubLog = Join-Path $logs ("hepta-title-only-stubs-{0}.txt" -f $stamp)
@($rows | Where-Object { $_.Category -eq 'EmptyStub' } | ForEach-Object { '{0}  <-  counterpart: {1}' -f $_.HeptaPath, $_.CounterpartPath }) |
    Set-Content -LiteralPath $stubLog -Encoding UTF8

Write-Host ''
Write-Host ('Mode: ' + $(if ($Apply) { 'APPLY' } else { 'DRY RUN (nothing changed)' }))
Write-Host ('Hepta notes examined: {0}' -f $rows.Count)
$rows | Group-Object Category | Sort-Object Name | ForEach-Object {
    $tag = if ($autoCats -contains $_.Name) { '  <- auto-movable' } else { '' }
    Write-Host ('  {0,-22} {1,6}{2}' -f $_.Name, $_.Count, $tag)
}
Write-Host ''
Write-Host 'What -Apply would do:'
$rows | Group-Object ScriptAction | Sort-Object Name | ForEach-Object { Write-Host ('  {0,-48} {1,6}' -f $_.Name, $_.Count) }
$rp = @($rows | Where-Object { $_.Category -eq 'ReferencedByPath' })
if ($rp.Count -gt 0) {
    Write-Host ''
    Write-Host 'Path-linked notes (kept in place; content compared for your information):'
    $rp | Group-Object ContentRelation | Sort-Object Name | ForEach-Object { Write-Host ('  {0,-22} {1,6}' -f $_.Name, $_.Count) }
}
Write-Host ('Report: {0}' -f $report)

$movable = @($rows | Where-Object { $_.ScriptAction -like 'MOVE*' })
$extra = @($movable | Where-Object { $autoCats -notcontains $_.Category }).Count
Write-Host ('Will move: {0} ({1} auto + {2} approved by you)' -f $movable.Count, ($movable.Count - $extra), $extra)

if (-not $Apply) {
    Write-Host ''
    Write-Host 'Next: open the report, filter Category = HeptaRicher / Differs / Ambiguous, and inspect.'
    Write-Host 'The DiffCommand column opens each pair in your diff tool (-DiffTool to change it).'
    Write-Host 'Merge INTO the left file (the counterpart that stays). Then add the hepta path (right file)'
    Write-Host 'to a text file and pass it with -Approved to include it in the move.'
    Write-Host 'When happy, re-run with -Apply.'
    return
}

# ---------------- apply ----------------
# Obsidian only matters when the target is the real vault (a test copy may be open or closed).
$realVault = 'C:\Users\dasco\Documents\clocs'
if (($vaultRoot -ieq $realVault) -and (Get-Process -Name 'Obsidian' -ErrorAction SilentlyContinue)) { throw 'Close Obsidian first, then re-run.' }
if ($movable.Count -eq 0) { Write-Host 'Nothing to move.'; return }
$answer = Read-Host ("Type YES to MOVE {0} notes out of {1} into {2}" -f $movable.Count, $vaultRoot, $QuarantineRoot)
if ($answer -ne 'YES') { Write-Host 'Cancelled.'; return }

$q = Join-Path $QuarantineRoot ("hepta-{0}" -f $stamp)
New-Item -ItemType Directory -Path $q -Force | Out-Null
$manifest = New-Object System.Collections.ArrayList
foreach ($r in $movable) {
    $rel = $r.HeptaPath.Substring($vaultRoot.Length + 1)
    $dest = Join-Path $q $rel
    $dir = Split-Path -Parent $dest
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    Move-Item -LiteralPath $r.HeptaPath -Destination $dest
    [void]$manifest.Add([pscustomobject]@{ Original = $r.HeptaPath; Quarantined = $dest; Category = $r.Category })
}
$mf = Join-Path $logs ("hepta-quarantine-manifest-{0}.csv" -f $stamp)
$manifest | Export-Csv -LiteralPath $mf -NoTypeInformation -Encoding UTF8
Copy-Item -LiteralPath $mf -Destination (Join-Path $q 'manifest.csv')
Write-Host ('Moved {0} notes to {1}' -f $manifest.Count, $q)
Write-Host ('To undo: powershell -ExecutionPolicy Bypass -File "{0}" -Restore "{1}"' -f $PSCommandPath, $mf)
