# Slice 3 — Muse import: design

Date: 2026-12-23 · Spec: `docs/spec.md` §5, §7 slice 3, §8 · Branch: `slice-3-import`

## Intent

Muse (the user's AI coach) writes plans and workout history as JSON. The user gets that JSON onto the iPhone by copying it from Muse or by saving a `.json` file, and imports it. The app shows exactly what will change, and nothing is saved until the user confirms. Plan changes from Muse reach the app without retyping. Sessions logged elsewhere (MoveMate, the Muse dashboard) join the history, so prefill and History stay complete.

The user is new to Swift: plain, well-structured code; no clever abstractions.

## Goals

1. **Import screen** with two inputs: **Paste** (Apple's `PasteButton`, so iOS shows no "Allow paste?" prompt) and **Choose File** (`.fileImporter`, JSON). The app also opens `.json` files sent to it from Files or the share sheet ("Open in Workout"), which go to the same screen.
2. **Auto-detect** plan file vs history file by its contents (top-level `planDays` → plan, `workouts` → history; neither or both → a clear error). One screen handles both.
3. **Preview before saving**: what will be added, changed and removed (detail below). **Import** applies it; **Cancel** changes nothing.
4. **Bad files change nothing** and give an error that names the field **and line** (spec §5), for example: "Line 14, `planDays[0].exercises[2].targetSets`: expected a whole number".
5. **Importing the same file twice adds nothing twice**: the second preview says "Nothing to change" and Import is disabled.
6. **Undo last history import**: removes the workouts that the most recent history import added (Hevy-style revert).
7. Slice 2 carry-overs fixed (list below).
8. Runs on the simulator and the user's iPhone 13; tests pass; merged to `main`.

## Non-goals

- Plan editor ("2b"), Lock Screen Live Activity (slice 7), time-sensitive notifications: deferred on purpose.
- CSV import (spec §2 says "later"). Direct Muse connector (slice 8).
- Undo for plan imports (user decision: the preview is the safety net; Muse can send a corrected file).
- Undo for anything older than the most recent history import.
- Merging duplicate exercises or renaming exercises in the app.

## Anti-goals

- **A plan import that changes or deletes logged history** (spec §3). Finished and in-progress workouts keep every set, title and copied target.
- Anything saved before the user taps Import. Anything partly saved when the import fails.
- Silent drops: every skipped item appears in the preview with its reason.
- A crash from a view still showing a deleted plan day.
- Any schema change (user decision: no V3 in this slice).
- Network access, dependencies, committing `history.json` / exercise images / the Team ID.

## Constraints

As slices 1–2: $0, Apple frameworks only, offline, iOS 27.0, Swift 6 strict concurrency, xcodegen (`project.yml`, never `.pbxproj`). Weights kg, reps Int. Schema stays V2.

## Approaches considered (how Undo remembers an import) — user chose A

- **A. Undo list outside the database — chosen.** After a history import, the IDs (`Workout.id`, UUID) of the workouts it added, plus the IDs of exercises it created, are stored in `UserDefaults` under one key. Undo deletes those that still exist. No schema change, so no migration risk to the store on the phone. The list can drift from the store (the user deletes a workout by hand); Undo just skips missing IDs.
- **B. Tag each imported workout in the database** (`importBatchID`). Clean, and it would allow undoing older imports, but it needs schema V3, a migration test and a fixture for an undo only needed for the last import.

## Design

### Two steps: preview, then apply (in WorkoutCore)

Reuse `PlanFile` / `PlanImporter` and `HistoryFile` / `HistoryImporter`; do not write parallel importers.

- `ImportFile.decode(data) throws -> ImportFile` with `case plan(PlanFile)` / `case history(HistoryFile)`. Detects the kind, decodes, runs the existing validation. Errors are `PlanImportError` (could be renamed `ImportError`; builder's call) with field **and line**.
- `PlanImporter.preview(file, context) -> PlanImportPreview` and `PlanImporter.apply(preview or file, removeMissingDays: Bool, context)`. Preview only reads the store. Apply re-checks and saves once.
- `HistoryImporter.preview(file, context) -> HistoryImportPreview` and `HistoryImporter.apply(...) -> ImportReceipt` (IDs of added workouts and created exercises).
- `seedIfEmpty` and the first-launch history load become thin callers of the same apply code, so the seed and the Import screen cannot drift apart.
- Preview types are plain structs with value data (names, numbers, text), so the UI and tests never need the models.

### Plan import rules (decided with the user)

Days and exercises are matched by name (`NameKey`: case-insensitive, trimmed).

- **A day in the file is the full new version of that day.** Its exercise list, targets (sets, rep range, rest, notes, superset group), order, `sortOrder` and `notes` become what the file says. Implementation: replace that day's `PlanExercise` rows (delete old, insert new). `PlanExercise` is referenced by nothing else, so this is safe.
- **A day in the file but not on the phone is added.**
- **Order clashes:** `sortOrder` values from a one-day file can equal those of days not in the file. Ties are allowed; everywhere days are listed, sort by `sortOrder`, then name. The preview shows the resulting day order when it changes.
- **A day on the phone but not in the file is left alone by default.** The preview lists it under "Not in this file" with a switch **"Also remove these days"**, **off by default**. Muse usually sends the whole plan but sometimes only one changed day, so absence can't mean delete.
- **Removing a day:** first set `planDay = nil` on every workout pointing at it (finished or in progress; `Workout.planDay` has no inverse, so SwiftData won't do this), then delete the day (its `PlanExercise` rows cascade). Workouts keep their title. The week strip's count drops that day naturally.
- **Renamed day** ("Pull" → "Pull A") shows as one added + one not in this file. The preview says so in words if exactly one day is added and one is missing ("Looks like a rename? Turn on 'Also remove' to replace Pull with Pull A").
- **Exercise library:** each entry in the file's `exercises` list updates the matching `Exercise` (muscles, equipment, form cues, unilateral, default rest) or adds a new one. **Exercises are never deleted** (history uses them). `demoVideoName` is never touched.
- **A day exercise not in the file's `exercises` list** is accepted if the library already has it (so a one-day file can be short). If it's in neither: the existing `unknownExercise` error, with its line.
- **Unfinished workout:** not changed. It already holds copies of its targets. If its day is removed, it loses the link (Start bar for that day is gone) but keeps its title and sets, and Resume still works.
- **Duplicate names inside the file** (two days or two exercises with the same name): the first wins, as today, and the preview lists "Skipped: second 'Pull' in the file".
- `PlanDay.name` and all names are stored trimmed (carry-over).

### History import rules

- Same mapping as slice 2's loader (noon start, `finishedAt` = start + duration, `inclineLevel` → `inclinePercent`, sides kept, sets grouped by exercise).
- **Duplicate** = a workout already on the phone with the same start (date at 12:00) and the same title, titles compared loosely (ignoring case, extra spaces, and the difference between `-`, `–` and `—`), because Muse rebuilds history from MoveMate and the same session can come back slightly re-typed; skipped and listed as "Already imported". A Muse session on a day the user also logged in the app, with a different title or time, is a **second workout**, and the preview flags it: "You also logged Pull on 23 Dec in the app".
  - Note: app-logged workouts start at the real time, not 12:00, so they never count as duplicates of an imported one. Intended.
- **Duplicate inside the same file** (same date + title twice): the first is imported, the second listed as "Skipped: appears twice in this file" (carry-over: no more silent skip).
- **New exercises** the file would create are listed by name in the preview ("New exercises: Cable Lateral Raise"), so a Muse typo is visible before it lands (Hevy lesson).
- `source` from the file (`movemate`, `dashboard`, …); unknown → `museImport`. `planDay` matched by name, else nil.

### Undo last history import

- After a history import, store `{ date, workoutIDs, createdExerciseIDs, summary text }` in `UserDefaults` (one key, replaced by each new history import). Plan imports don't touch it.
- The Import screen shows "Last import: 3 workouts on 23 Dec — **Undo**" when a record exists. Confirm dialog: "Remove the 3 workouts this import added, including any edits you made to them? Workouts you logged in the app are not affected." (Edited imported workouts are removed too, as in Hevy; no change tracking.)
- Undo deletes the listed workouts that still exist, then the listed exercises that nothing uses any more (no set, no plan exercise, no workout exercise refers to them). Saves once, clears the record.
- The first-launch bundled history load does not create an undo record.

### Reading pasted text and versions

- Chat apps often wrap JSON in a Markdown fence (```` ```json … ``` ````) or add a sentence around it. Before detection, if the text contains a fenced block, use its contents; otherwise use the text from the first `{` to the last `}`. Line numbers in errors count lines of the **text as pasted** (the extracted part's offset is added back), so they match what the user sees in Muse.
- Curly quotes are not "fixed": they would be invalid JSON and give a syntax error with its line.
- `version` must be `1`; anything else gives "This file uses format version N; this app reads version 1."

### Errors with line numbers

`JSONDecoder` gives a coding path, not a line. Add a small helper in WorkoutCore that, given the raw text and a coding path, finds the line where that key or array element starts (a simple scanner that tracks strings, nesting and array indices; no third-party parser). For syntax errors, Foundation's error carries a character index; convert it to a line. If the line can't be found, show the field only. Muse often sends a whole file on one line, so errors also give the character on that line and quote about 20 characters each side. Errors read: "Line N, character C, `field`: reason Near: "…"". The malformed-file tests check both the field and the line (carry-over).

### Screens

- **Entry:** an "Import from Muse" button in the Plan home toolbar (next to "Empty Workout"), and from opening a `.json` file into the app. Presented as a sheet.
- **Import sheet, empty state:** short explanation, `PasteButton`, "Choose File", and the Undo row if present.
- **Preview** (same sheet, after a file is read): a header ("Plan from Muse: 5 days" / "History: 4 workouts"), then grouped sections in a `List`:
  - Plan: **Added days**, **Changed days** (each expands to per-exercise lines: "+ Cable Fly 3×10–12", "− Pec Deck", "Lat Pulldown: 3→4 sets, rest 150→120 s"), **Unchanged days** (collapsed count), **Not in this file** + the remove switch (turning it on shows "Will remove: …" and how many past workouts lose their day link), **Exercise library** changes, **Skipped**.
  - History: **Will add** (date, title, set count, source), **Already imported**, **Skipped**, **New exercises**, same-day flags.
  - Bottom: **Import** (lime, disabled when nothing changes), **Cancel**.
- **Error state:** the message from above, a "Try another" button; nothing saved.
- **After Import:** the sheet closes and a short confirmation shows ("Plan updated: 1 day changed, 2 exercises added").
- Exact layout, wording and colours follow `Theme`; builder's call within the above.

### Safety for open views

The import sheet is always shown over the Plan home at its top level, so no day detail is on screen during apply. Opening a `.json` from outside the app:

- If a live workout or a History edit is open, the file is held and a small banner says "Muse file ready to import — finish or close the workout to review it"; the import opens once that screen closes. A workout is never interrupted.
- Otherwise the app switches to the Plan tab, goes back to its top level, and shows the import sheet. The Plan tab's navigation path therefore lives in `AppState`.
- A second file arriving while one is held replaces it. Still, any view that can show a `PlanDay` (day detail, plan card, Start bar) checks `isAlive` before reading it, the same pattern as slice 2.

### Opening files from outside

Register the app for JSON (`public.json`) in `project.yml` (document types in the target's Info.plist properties) and handle the URL with `.onOpenURL`, reading it through a security-scoped URL. Files are read in full and then released; nothing is copied into the app's folder. Exact Info.plist keys: builder checks with Context7.

### Other slice 2 carry-overs

- **Plan seed fails at launch → history loads with nil links:** load the bundled history only once `planSeeded` is true; otherwise leave `historyLoaded` unset so the next launch tries both again.
- Silent same-file duplicate, untrimmed `PlanDay.name`, field-only errors, the field-blind malformed test: covered above.

## Testing

**Swift Testing in WorkoutCore** (in-memory container; fixtures inline with **invented numbers**, never the real `history.json`):

- Detection: plan, history, neither, both; not JSON.
- Plan preview: added / changed / unchanged / not-in-file days; per-exercise diff lines; library updates; skipped duplicates; rename hint.
- Plan apply: day replaced fully; missing days kept with the switch off, removed with it on; removed day's workouts keep title and sets, lose the link; unfinished workout untouched; exercises never deleted; one-day file using library exercises; same file twice → second preview empty and apply adds nothing; a bad file leaves the store exactly as before.
- History preview/apply: added, already imported, duplicate inside the file listed, new exercises listed, same-day flag; receipt IDs correct; second run adds nothing.
- Undo: removes only the listed workouts; keeps app-logged ones; removes created exercises only if unused; skips IDs already gone; clears the record.
- Errors: field **and** line for a type mismatch, a missing key, a syntax error, an unknown exercise.
- Launch: history waits for a successful plan seed.
- Existing seed/history/migration tests still pass.

**UI test:** Plan home → Import → paste a plan with one changed day (put on the pasteboard by the test) → preview shows the change → Import → day detail shows the new target.

**Manual test note** (simulator + iPhone 13): paste a full plan from Muse; paste a one-day plan; toggle "Also remove" and check History keeps old workouts; import a history file twice; Undo; open a `.json` from Files and from the share sheet; bad JSON shows field and line; an in-progress workout survives a plan import; airplane mode throughout.

## Acceptance

- `xcodegen`, iOS simulator build, `swift test` and UI tests green.
- On the iPhone 13 over the existing install: plan and history intact, a real Muse paste imported, Undo works.
- `git ls-files` shows no `history.json`, no `data/exercise-images/*.jpg`, no `Local.xcconfig`.
- Merged to `main`.

## Decided with the user

- Plan days in the file replace that day; days not in the file are kept; "Also remove these days" switch, off by default.
- Undo only for the most recent history import (Hevy-style); no undo for plan imports.
- Several history imports allowed (unlike Hevy's one-at-a-time rule); duplicates skipped instead.
- Duplicate history = same date + title; other same-day sessions are second workouts, flagged in the preview.
- Undo list kept outside the database (approach A); no schema change.

## Builder's calls already made

- Auto-detect plan vs history; one Import screen; entry in the Plan home toolbar.
- A day exercise may come from the library when the file's `exercises` list omits it.
- Undo also removes exercises the import created if nothing uses them.
- Removed day → workouts' links cleared by hand before delete.
- History waits for a successful plan seed.
- Line numbers via a small in-house scanner.
- Pasted text: Markdown fences and surrounding chat text stripped; lines count from the text as pasted; curly quotes not fixed.
- Only format `version` 1 is accepted.
- Duplicate titles compared loosely (case, spaces, dash variants).
- Undo also removes imported workouts the user edited since; the confirm dialog says so.
- `sortOrder` ties allowed, broken by name.
- A `.json` opened mid-workout waits until the workout screen closes.

## Left to the builder

Type and file names beyond the above; exact preview layout and wording; whether `PlanImportError` is renamed; how the UI test puts JSON on the pasteboard.
