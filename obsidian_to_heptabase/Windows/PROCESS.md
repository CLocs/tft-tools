# Obsidian -> Heptabase migration: process and lessons

Written 2026-12-05 after the first full import. Purpose: a repeatable procedure for the next attempt, plus a record of what we learned. Read README.md for the script run order. This file explains the reasoning and the pitfalls.

Status key: [verified] = observed in this migration. [docs] = from Heptabase or tool documentation, not tested by us. [unverified] = a guess, test before relying on it.

## Ground rules

1. The live vault (C:\Users\dasco\Documents\clocs) is never edited. All changes happen on the copy (clocs-work). [verified]
2. Refresh the copy with 01-refresh-work-copy.ps1 only BEFORE running 02/03 scripts. Refreshing after them overwrites their changes. [verified]
3. One zip, one import. Heptabase does not merge duplicates on re-import. If an import has to be redone, wipe first (wipe-heptabase.ps1, then Empty Trash in the app). [verified]
4. Only one private space exists per account, so "import into a scratch space" is not an option. [verified]

## Procedure

1. Audit the live vault read-only (file counts, extensions, plugins, top-level folders).
2. Robocopy to clocs-work, excluding .opencode, .trash, .git, .claude, .agents, .copilot, .obsidian. [verified]
3. 02-park-hepta-stubs.ps1, then 02b-restore-substantive-hepta.ps1: handle the old Heptabase export folder (hepta-20240513) that lives inside the vault. Title-only stubs get parked, substantive notes stay. On 2026-12-05: 02 parked 111 and listed 16 for review; 02b restored 47 (>= 200 B), parked 7 stubs (< 100 B), renamed 5 exact-name collisions. [verified] These two passes are one size rule with a review pause. Leave them split on the current work copy (02b expects 02's parked files). Collapse them only on a fresh robocopy.
4. 03-convert-image-links.ps1: Heptabase does not convert Obsidian image embeds written as ![[name.png]]. They must become ![](relative/path%20encoded.png). Obsidian finds attachments by name anywhere; Heptabase resolves relative to the note. [verified]
5. 03a / 03b (dry run first, then -Apply): recover images missing from the vault using a Heptabase backup export. Journal images match by POSITION, not by name, because Heptabase renumbers "image N.png" per export (offset +1 in our case). Card images match by assets folder + filename. Either order is fine (the 2026-12-05 run did 03b, then 03a). Re-run 03 afterwards. The last 03 left 20 lines in missing-images.txt. [verified]
6. Move noise folders (copilot plugin docs) into clocs-work-parked. [verified]
6b. 05-normalize-pocket-names.ps1 (dry run, then -Apply): unique Pocket filenames plus link rewrite. Applied on clocs-work 2026-12-05 at 22:02 (639 files). state.txt does not record it. It ran after 04, so clocs-work.zip still has summary.md names; delete that zip and run 04 again before the next import. Import of the new titles is untested. Because it runs on the work copy every cutover, files Pocket adds later get fixed on the next full re-import. Only new files imported on their own after cutover still need another answer (see the open Pocket question).
7. 04-zip-for-heptabase.ps1: 7-Zip, zip format, UTF-8 filenames (-mcu=on on the command line, cu=on in the GUI Parameters box). -mcu=on was accepted and wrote clocs-work.zip (549 MB, 18:17 on 2026-12-05). [verified] Import of that 7-Zip archive has not been done. [unverified] The import that kept dashes and curly quotes in titles used WinRAR. [verified] Confirm again after the re-zip that includes the Pocket renames.
8. wipe-heptabase.ps1 (not ours, written with Gemini; reviewed, unmodified), type WIPE, then Empty Trash in the app. [verified]
9. Import > Obsidian in the desktop app. PC awake, app open. The first full import took roughly an hour, mostly downloading remote images. Result: "9818 cards and 3190 journals imported". [verified] The work copy on 2026-12-06 is about 14,000 files. Heptabase's maximum import size was not hit, so the ceiling is still unknown.
10. Verify (checklist below).

## Verification checklist after import

- Card Library count vs the import dialog (dialog total plus whatever cards existed before).
- A few titles containing dashes, curly quotes, ampersands.
- Journal entries: recent, old, and ones with images.
- Readwise, Pocket, PDFs present.
- Tag Database populated.
- Plain-text [[...]] links: expected for targets that are not notes. Search a few.
- Settings sync status. We saw "Connection blocked by a certificate error" and "Changes not saved" right after import. Cause not determined (possibly antivirus/VPN HTTPS inspection). Reopen the app and re-check the count.

## Known gaps from the first run

- About 20 image references (~16 distinct) were not recoverable: Obsidian-era "Pasted image 2024..." files, five "Exported image 202410..." files, one whiteboard image, one GIF. They import as broken-image placeholders.
- Wikilinks written as folder paths, e.g. [[Pocket/Conversations/2026-12-01/<title>/summary]], stay as plain text. Every Pocket conversation folder holds summary.md, transcript.md, mindmap.md, action-items.md, so Heptabase gets hundreds of cards with identical titles and cannot resolve a path-style link. [Cause inferred from folder listing and Heptabase's title-based linking; not confirmed inside the app.] The Pocket folder also has duplicate conversation folders ("Chat with X ..." and "X ..."), same sizes.
- Links to names with no note (e.g. people without a page) stay plain text. Expected.

## Heptabase facts worth knowing

- Import links wikilinks and relative markdown links only when the target file is in the SAME import. An incremental import of new files will not link to cards from an earlier import. [docs]
- Readwise: built-in sync (Settings > Connections, paste token), polls every 15 seconds, does not overwrite highlights you edited in Heptabase. [docs] Overlap with the imported Readwise markdown is likely, so pick one source or expect duplicates. [unverified]
- CLI: Settings > AI Features > CLI, needs desktop app v1.91.0 or later. Can list/read cards, create notes from Markdown (note create), edit journals, manage tags and whiteboards. [docs]
- Links created through the CLI: a community skill reports that [[Card Title]] written via note create/append is stored as literal text, and real card links need a ProseMirror card node written via note save. [unverified, third-party; test before depending on it]
- No plugin system and no HeyPocket integration found. [docs/search]

## Open question: ongoing Pocket (HeyPocket) workflow

Pocket output currently lands as files in the vault via an Obsidian-side integration. Investigate before committing to a full switch:

1. How exactly do Pocket files get into the vault today (plugin, web clipper template, manual export)? Record the folder layout and filename pattern it produces.
2. Can the export be configured to write unique filenames (date + title + kind) instead of summary.md / transcript.md?
3. Cost per new note of each ingestion route into Heptabase: (a) zip + Import of only the new files (no links to older cards), (b) heptabase CLI note create (links need extra work), (c) paste manually.
4. Do journal-to-Pocket links need to be real links, or is plain text acceptable for Pocket?
5. Decide: keep Obsidian as the ingestion/capture layer and Heptabase for thinking, or move everything.

## Decision log

- 2026-12-05: First full import completed. Obsidian vault untouched and remains the fallback. Full-switch decision depends on the Pocket and Readwise answers above.
- 2026-12-06: Checked the work copy against the runbook. 05 had been applied after 04, so the existing zip is stale. 02 and 02b stay as two scripts until the next fresh robocopy. 03a and 03b stay separate; their order does not matter.
