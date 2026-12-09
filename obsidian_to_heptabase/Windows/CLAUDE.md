# Heptabase migration: instructions for Claude Code

This repo holds the scripts and notes for migrating Colin's Obsidian vault to Heptabase. Read `README.md` (script run order) and `PROCESS.md` (reasoning, pitfalls, open questions, decision log) before changing anything.

## Hard rules

- NEVER modify, move, or delete anything in the live vault: `C:\Users\dasco\Documents\clocs`. It is the fallback. Read-only audits only. The single exception is `06-clean-live-hepta.ps1`, which Colin may choose to run himself (dry run first, `-Apply` only on his instruction; it moves, never deletes, and can be undone with `-Restore`). Claude must not run it with `-Apply`.
- All edits happen on the work copy: `C:\Users\dasco\Documents\clocs-work`. Parked files live in `C:\Users\dasco\Documents\clocs-work-parked`.
- Never robocopy onto `clocs-work` again after scripts 02/02b/03/05 have run. It would undo them. To start over, delete both work folders and run 01 again.
- Do not run `04-zip-for-heptabase.ps1` or `..\wipe-heptabase.ps1` unless Colin says so in this session. The wipe clears his Heptabase data. One zip, one import.
- Scripts that change files must default to a dry run and need an explicit `-Apply`. Keep that convention in new scripts. They must refuse to run on the live vault path.
- Do not delete user files. Move them to the parked folder and log what moved.
- Colin is journaling in Obsidian until the final cutover. Anything typed into Heptabase before the final import is wiped by the re-import.

## Environment

- Windows, PowerShell 5.1. Run scripts with `powershell -ExecutionPolicy Bypass -File <script>`.
- `[IO.Path]::GetFileName` throws on `? * < >` in names; use the `Get-Leaf` helper in script 03.
- `Export-Csv` needs `-Encoding UTF8` or non-ASCII paths are corrupted. Write note files as UTF-8 without BOM.
- Use `-LiteralPath` everywhere; note names contain brackets, quotes, dashes.
- robocopy exit codes 0 to 7 mean success.
- Heptabase CLI (`heptabase ...`) needs the desktop app running (v1.91.0 or later). Its behavior for linking is unverified; see `PROCESS.md`.

## Privacy

`logs/`, zips, and CSVs contain personal note titles and paths. They are in `.gitignore`. Do not commit them, and do not push this repo to a public remote.

## Things not yet settled (see PROCESS.md)

- Whether Colin does a full switch or keeps Obsidian as the capture layer. It depends on the Pocket (HeyPocket) answer and Readwise linking.
- Ongoing ingestion of new Pocket files after cutover.
- `05-normalize-pocket-names.ps1` was applied on `clocs-work` after `04`. `clocs-work.zip` still has the old Pocket filenames. Delete that zip and run 04 again before any import. Do not run 01 against this copy.

## When you finish a change

Update `README.md` if the run order changed and add a dated line to the decision log in `PROCESS.md`. Mark each claim as verified, from the docs, or unverified.
