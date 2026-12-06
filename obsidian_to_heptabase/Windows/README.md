# Obsidian -> Heptabase migration runbook

Goal: full switch to Heptabase. The live Obsidian vault (`C:\Users\dasco\Documents\clocs`) is the
fallback and is never modified. All edits happen on a copy (`clocs-work`).

## Run order

| Step | Script | What it does | Touches |
|---|---|---|---|
| 0 | (manual) | Heptabase backup export exists and opens. Done 2026-12-05, stored on Google Drive. | nothing |
| 1 | `01-refresh-work-copy.ps1` | robocopy live vault -> `clocs-work` (skips .opencode, .trash, .git, .claude, .agents, .copilot, .obsidian). `hepta-20240513` is INCLUDED. | `clocs-work` |
| 2 | `02-park-hepta-stubs.ps1` | Moves hepta copies that are no larger than a same-named note elsewhere to `clocs-work-parked\hepta-stubs`. Larger ones are listed in `logs\hepta-review.txt`. | `clocs-work` |
| 2b | `02b-restore-substantive-hepta.ps1` | Fixes 02's size rule: brings parked hepta copies with real content (>= 200 B) back, parks tiny review-list stubs (< 100 B), and adds " (heptabase 2024)" to a hepta copy only when its name exactly matches its counterpart. Log: `logs\hepta-restore.txt`. | `clocs-work` |
| 3 | `03-convert-image-links.ps1` | Rewrites `![[img]]` embeds and bare-filename image links to relative markdown links. Missing images listed in `logs\missing-images.txt`. | `clocs-work` |
| 3a | `03a-recover-journal-images.ps1` | Recovers missing Journal images from the Heptabase backup by POSITION (backup renumbers `image N.png` on export; name matching gives wrong pictures). Dry run by default; add `-Apply`. Re-run 03 afterwards to refresh the missing list. Report: `logs\journal-image-recovery.txt`. | `clocs-work` |
| 3b | `03b-recover-card-images.ps1` | Same idea for non-Journal notes (hepta cards, whiteboards): looks up the missing `<name>-assets\<file>` by the SAME folder and file name in the backup's Card Library/Whiteboard/Highlight. Names match for cards (checked by eye on two); Journal is excluded because its numbers are shifted. Dry run by default; `-Apply` copies. Report: `logs\card-image-recovery.txt`. | `clocs-work` |
| 3c | `05-normalize-pocket-names.ps1` | Gives every Pocket `summary/transcript/mindmap/action-items.md` a unique name (`<date> <conversation> - <kind>.md`) and rewrites `[[Pocket/.../summary]]` links to match, so Heptabase can resolve them. Dry run by default; `-Apply` changes files. Run after 03, before 04. UNTESTED. Logs: `logs\pocket-*.txt/csv`. | `clocs-work` |
| 4 | `04-zip-for-heptabase.ps1` | 7-Zip, zip format, UTF-8 names -> `clocs-work.zip`. | new zip |
| 5 | `..\wipe-heptabase.ps1` | Existing Gemini-made script. Clears Heptabase via its CLI. Then empty Trash by hand. | Heptabase |
| 6 | (manual) | Heptabase desktop app: Import > Obsidian > upload `clocs-work.zip`. | Heptabase |

`tools\compare-hepta-to-vault.ps1` is a read-only audit of the live vault; run any time.

## Rules

- Never run robocopy on `clocs-work` again after step 2 or 3. It would copy the parked stubs back and
  overwrite converted notes. Script 01 refuses once `clocs-work-parked\state.txt` exists.
- To start over: delete `clocs-work` and `clocs-work-parked`, then run 01 again.
- One zip, one import: Heptabase links notes by matching files within the same import, so splitting into
  batches may leave cross-batch `[[links]]` unresolved (a later-import relink test was not run).
- Pick a cutover time. Notes written in Obsidian after step 1 will not be in Heptabase.

## Findings so far (from the trial, 2026-12-05)

- Filenames with en/em dashes and curly quotes survived import (zipped with WinRAR).
- Journal notes named by date import as dated journal cards. PDFs import as PDF cards.
- `![[image]]` embeds were NOT converted by Heptabase; the converter fixes that (verified on one recipe card).
- Wikilinks resolve only to notes present in the same import; unresolved ones stay plain text.
- About half of `hepta-20240513` is title-only stubs; keeping them preserves link targets.
- Some images are missing from the vault itself (e.g. `Exported image 20241021071433-0.png`). Check
  `logs\missing-images.txt`; the Heptabase backup export may contain originals.

## After the import: checks

1. Card count vs expectation; sort by newest.
2. Sample titles with dashes/curly quotes; sample Journal, Readwise, Pocket cards.
3. Images display (recipes, journals). 4. PDF cards open. 5. Tag Database populated.
6. Count remaining plain-text `[[...]]` links to size what did not resolve.

## Open items / unverified

- Heptabase import size limits and duration for ~14k files are unknown; use the desktop app, keep the PC awake.
- `04` assumes 7-Zip's CLI switch `-mcu=on` matches the docs' `cu=on`.
- Whether Heptabase's CLI can drive journaling/automation (the wipe script uses `heptabase card/journal/whiteboard/tag` commands).
