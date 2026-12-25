# Slice 2b hand-off: Plan editor

Written 2026-12-25 for the coordinator session. Merged to `main` as `6380875` (branch `slice-2b-plan-editor`).
Design: `docs/superpowers/specs/2026-12-25-slice-2b-plan-editor-design.md`. Plan: `docs/superpowers/plans/2026-12-25-slice-2b-plan-editor.md`.

## What shipped

- **Edit Plan** (pencil on the Plan tab): add, rename, reorder and delete days. Deleting asks first and says how many logged workouts stay.
- **Edit Day** (pencil on a day, or tap a day in Edit Plan): rename the day; add exercises from the library, remove and reorder them.
- **Edit Exercise:** sets 1–10, reps 1–50, rest 0–10 minutes in 15 s steps. Cardio has no rep range.
- **Empty plan:** the Plan tab shows Add Day and Import from Muse.
- Every change saves at once; there is no Cancel or undo. A day's name saves on Return or on leaving.
- No data-model change, no new dependency, imports unchanged. The logic is `PlanEditor` in `Packages/WorkoutCore/Sources/WorkoutCore/Plan/`. The importer now shares its code for removing a day.

## Checked

- **Unit tests:** 501 pass on the merged `main` (469 before).
- **UI tests:** 10 of 10 passed on `3a12163`, the last code change, on an iPhone 17 simulator. Seven are new, in `UITests/PlanEditorUITests.swift`.
- **The re-run asked for before starting:** on `main`, 2 of the 3 old UI tests passed and the import test failed once, then passed 3 times in a row with no code change. The app had been given text that wasn't the plan. The likely cause is the Mac's clipboard being shared with the simulator; this isn't proven. It has passed in both runs since. Don't copy anything on the Mac while it runs.
- **iPhone 13 (by the user):** plan and history kept; add, rename, reorder and delete a day; edit numbers in airplane mode and reopen; train from a new day; remove every exercise. Ticked in the README.

## Not confirmed on the iPhone

Still unticked in the README's slice 2b list:

- Edit a day while its workout is open (unit-tested).
- Import a Muse plan after hand edits (unit-tested).
- Open a Muse file while the editor is open, and after typing a new day name. The code doesn't guarantee that the name is saved before the preview is made.
- VoiceOver and the largest text size.

## The user's decisions

- **Scope:** only what the brief planned. No new library exercises, duplicated days, superset editing or saving a workout's changes to the plan.
- Each change saves at once, instead of Save / Cancel.
- Imports stay as they are: no "edited by hand" warning. Muse seeing the plan waits for slice 8.
- Approved with the design: exercises can't be renamed; the limits apply to hand edits only, not Muse files; removing an exercise doesn't ask first.

## Decisions made while building

- Rest goes to the next multiple of 15, so Muse's 100 s becomes 105 or 90.
- A refused name in Add Day brings the box back with the reason and the typed text.
- Done is only on the editor's first screen; deeper screens have Back.
- The delete message counts finished workouts only.
- A `.json` file opened while the editor is up waits until it closes, and a banner says so.
- An empty day hides its Overview heading.
- Commit trailers name the model that wrote each commit.

## New backlog items

- Cardio rows don't show edited sets or rest; they show the notes or "Cardio".
- VoiceOver isn't told when a day name is refused. The reason is on screen.
- A Muse file opened while the Add Day box is up on the empty Plan screen isn't held back.
- No unit test for the rest rounding (`PlanExerciseEditorView`), or for a Watch workout whose plan day was deleted.
- After hand reordering, a Muse file can give two days the same number, until the next hand edit to the list of days.
- Limits on Muse files (sets ≤ 0, low > high and so on) are still in the slice 3 backlog.
