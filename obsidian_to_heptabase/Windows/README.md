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
| 3a | `03a-recover-journal-images.ps1` | Recovers missing Journal images from the Heptabase backup by POSITION (backup renumbers `image N.png` on export; name matching gives wrong pictures). Dry run by default; add `-Apply`. Report: `logs\journal-image-recovery.txt`. | `clocs-work` |
| 3b | `03b-recover-card-images.ps1` | Same idea for non-Journal notes (hepta cards, whiteboards): looks up the missing `<name>-assets\<file>` by the SAME folder and file name in the backup's Card Library/Whiteboard/Highlight. Names match for cards (checked by eye on two); Journal is excluded because its numbers are shifted. Dry run by default; `-Apply` copies. Report: `logs\card-image-recovery.txt`. | `clocs-work` |
| 3c | `05-normalize-pocket-names.ps1` | Gives every Pocket `summary/transcript/mindmap/action-items.md` a unique name (`<date> <conversation> - <kind>.md`) and rewrites `[[Pocket/.../summary]]` links to match. Dry run by default; `-Apply` changes files. Run after 03, before 04. Logs: `logs\pocket-*.txt/csv`. Applied on this work copy 2026-12-05 (639 files), after the zip; see status below. | `clocs-work` |
| 4 | `04-zip-for-heptabase.ps1` | 7-Zip, zip format, UTF-8 names (`-mcu=on`) -> `clocs-work.zip`. Refuses if the zip already exists. | new zip |
| 5 | `wipe-heptabase.ps1` | Clears Heptabase via its CLI (`card`, `journal`, `whiteboard`, `tag`). Type WIPE, then empty Trash by hand. | Heptabase |
| 6 | (manual) | Heptabase desktop app: Import > Obsidian > upload `clocs-work.zip`. | Heptabase |

3a and 3b can run in either order. Re-run 03 after both so `logs\missing-images.txt` is the leftover list. 02 and 2b are one size rule with a review pause between them. Leave them as two scripts on this work copy: 02b expects the files 02 already parked. Fold them into one script only when starting from a fresh robocopy.

Before zipping, move noise folders that 01 does not exclude into `clocs-work-parked`. Copilot plugin docs were moved on the first run. `.copilot` itself is already skipped by 01.

`tools\compare-hepta-to-vault.ps1` is a read-only audit of the live vault; run any time.

## Work copy status (2026-12-06)

`clocs-work-parked\state.txt` records 02, 02b, 03 (three times), 03b, 03a, and 04. It does not record 05.

- 02 parked 111 and listed 16 for review. 02b restored 47 (>= 200 B), parked 7 more stubs (< 100 B), and renamed 5 exact-name collisions.
- 03a and 03b ran after the first 03 (03b first). The last 03 left 20 lines in `logs\missing-images.txt`.
- The work copy is about 14,000 files. `clocs-work.zip` (549 MB, 18:17 on 2026-12-05) still has the old Pocket `summary.md` names. 05 ran at 22:02. Delete that zip and run 04 again before the next import.
- Do not robocopy onto this copy.

## Live-vault hepta cleanup (script 06, separate from the run order above)

`06-clean-live-hepta.ps1` is the only script that can change the live vault. It is optional and independent of the
Heptabase import, but doing it BEFORE the next refresh (step 1) makes steps 2 and 2b mostly unnecessary.

1. Rehearse on a copy: `-Vault <copy> -QuarantineRoot <copy-quarantine>`. Dry run first (default), then `-Apply`, then `-Restore`.
2. Dry run on the real vault. The report's `ScriptAction` column says what `-Apply` will do per note:
   MOVE (true duplicates only, plus notes you approve), KEEP (title-only stubs, unique to hepta, or linked by path), REVIEW (Differs, HeptaRicher, Ambiguous).
3. Merge the REVIEW notes by hand (e.g. Beyond Compare, via the report's `DiffCommand` column). Merge INTO the left file, the
   counterpart that stays. Snapshot the live vault first: merging edits live files.
4. List the merged hepta paths in a text file and pass it with `-Approved`. Close Obsidian, then `-Apply`. Moves go to the
   quarantine folder with a manifest; `-Restore <manifest>` undoes them.
5. Distribute the remaining unique hepta notes into your regular folders deliberately. Move each note together with its
   `<name>-assets` folder, preferably inside Obsidian so it updates links. Fix or keep the notes linked by path.
6. Only then start the migration pipeline again from step 1 (delete `clocs-work` and `clocs-work-parked` first).

## Rules

- Never run robocopy on `clocs-work` again after step 2, 3, or 3c. It would copy the parked stubs back and
  overwrite converted notes and Pocket renames. Script 01 refuses once `clocs-work-parked\state.txt` exists.
- To start over: delete `clocs-work` and `clocs-work-parked`, then run 01 again.
- One zip, one import: Heptabase links notes by matching files within the same import, so splitting into
  batches may leave cross-batch `[[links]]` unresolved (a later-import relink test was not run).
- Pick a cutover time. Notes written in Obsidian after step 1 will not be in Heptabase.

## Findings so far (from the trial, 2026-12-05)

- Filenames with en/em dashes and curly quotes survived import (zipped with WinRAR).
- Journal notes named by date import as dated journal cards. PDFs import as PDF cards.
- `![[image]]` embeds were NOT converted by Heptabase; the converter fixes that (verified on one recipe card).
- Wikilinks resolve only to notes present in the same import; unresolved ones stay plain text.
- About half of `hepta-20240513` is title-only stubs. The first import kept them, which preserves link targets. Steps 2 and 2b now park those stubs and keep the substantive copies.
- Some images are missing from the vault itself (e.g. `Exported image 20241021071433-0.png`). Check
  `logs\missing-images.txt`; the Heptabase backup export may contain originals.

## After the import: checks

1. Card count vs expectation; sort by newest.
2. Sample titles with dashes/curly quotes; sample Journal, Readwise, Pocket cards.
3. Images display (recipes, journals). 4. PDF cards open. 5. Tag Database populated.
6. Count remaining plain-text `[[...]]` links to size what did not resolve.

## Open items / unverified

- Heptabase's maximum import size is unknown. This vault already imported in about an hour (9,818 cards and 3,190 journals). Use the desktop app and keep the PC awake.
- `-mcu=on` was accepted: 04 wrote the zip. Import of a 7-Zip archive is still unverified. The import that kept dashes and curly quotes used WinRAR.
- The wipe already drove `card`, `journal`, `whiteboard`, and `tag` commands. Still open: creating notes through the CLI, and whether `[[links]]` written that way become real card links. See PROCESS.md.
- Pocket rename is on the work copy and not in the current zip. Import of the new titles is untested.
- Ongoing Pocket ingestion and Readwise overlap are undecided. The full-switch decision waits on those. See PROCESS.md.
