# Slice 2b: plan editor (design)

Date: 2026-12-25 · Brief: `docs/slices/slice-2b-brief.md` · Spec: `docs/spec.md` §4 item 2, §7 slice 2 · Branch: `slice-2b-plan-editor`

## Intent

The user can change the workout plan by hand on the iPhone, without going through Muse. Typical use: Lat Pulldown from 3 sets to 4, or its rest from 90 s to 120 s, in a few taps. They can also build a new day from scratch and train from it.

The user's scope rule: only what the brief planned for 2b.

## Goals

- Days: add, rename, reorder, delete.
- Exercises in a day: add from the existing library, remove, reorder.
- Targets: sets, rep range, rest.
- Works offline; edits survive closing the app.

## Non-goals

Creating library exercises, renaming exercises, editing notes or supersets, duplicating a day, saving a workout's changes back to the plan, undo, editing on the Watch, any change to imports (including value checks on Muse files), any data-model change.

## Anti-goals

- Plan edits that change or delete logged workouts or sets, or a workout in progress.
- A crash from a screen still showing a deleted day or row.

## Approaches

- **A. Each change saves at once (chosen by the user).** Fewest taps, matches how workouts are edited today, nothing lost if the app closes. No Cancel: a mistake is changed back by hand.
- **B. Save / Cancel on a draft.** Cancel undoes the whole edit, but edits are lost if the app closes first, and it needs a temporary copy of the day.
- Ruled out: tapping a row on the normal day screen. Slice 5 needs that tap for the demo.

## Screens

**Edit Plan** (sheet, from a new Edit button on the Plan home screen)
- Lists the days. Drag to reorder, swipe to delete, tap to open the day's editor. Done closes the sheet.
- "Add Day" asks for a name, then adds the day at the end.
- Deleting asks first: "Delete Pull? Its 10 exercises leave the plan. Your 6 logged workouts stay in History." This is the only place to delete a day.

**Edit Day** (from Edit Plan, or an Edit button on the day screen)
- Name field, then the exercises: drag to reorder, swipe to remove (no confirmation), tap to edit targets.
- "Add Exercise" opens the existing picker and adds to the end.
- A footer under the name says that Muse matches days by name, so a file with the old name adds a second day.
- An empty or already used name isn't saved; a message says why, and leaving the screen keeps the old name.

**Edit Exercise** (pushed from Edit Day)
- Steppers for sets, lowest reps, highest reps and rest. Each step saves.
- Cardio shows sets and rest, with no rep range. A strength exercise without a rep range has a button to add one.

**Changes to existing screens**
- Plan home with no days: a message with Add Day and Import instead of the week strip and cards. The week strip would otherwise say "0 of 0".
- Day screen with no exercises: "No exercises yet".

## Rules (WorkoutCore, `PlanEditor`)

- Every function saves straight away and rolls back if saving fails, like the importer.
- **Limits:** sets 1–10, reps 1–50, rest 0–600 s in 15 s steps. Raising the lowest reps above the highest moves the highest with it, and the reverse. A value from Muse outside the limits stays until the user changes that value.
- **New exercise row:** strength 3 sets × 8–12, cardio 1 set and no rep range, both with the exercise's default rest.
- **Names:** trimmed, not empty, unique by `NameKey` (ignores case and outer spaces). Changing only the capitals of a day's own name is allowed.
- **Numbering:** days 1…n and exercises 0…n−1 after every add, delete and reorder. The "Day N" label and card colour follow the position.
- **Deleting a day** clears `Workout.planDay` on its workouts by hand, because SwiftData won't (the relationship has no inverse). The importer and the editor share one function for this.
- `supersetGroup` and `notes` keep their values when other fields change.

## Effects to expect

- A workout in progress keeps its own copy, title included. Edits apply the next time the day is started. If its day is deleted, it carries on as a workout without a plan day.
- Past workouts keep the day's old name after a rename.
- Deleting a day trained this week lowers the "completed this week" count, because that count goes by plan day.
- After a reorder, Muse's next file can show "Day position changed" or a new day order in the preview.

## Technical notes

- No schema change: the store stays on `WorkoutSchemaV2`.
- Any view that takes a model checks `isAlive` before reading it, and an open editor shows nothing once its day or row is gone.
- A `.json` file opened while the editor is up waits until the editor closes, as it does for History edits.
- The editor sheet shows its own error alert, because the app's alert can't appear over a sheet.

## Testing

- **Unit tests (Swift Testing):** add, rename, name clashes, reorder and renumber, remove; limits and rep range; `supersetGroup` and notes preserved; deleting a day with linked workouts, finished and in progress; a workout in progress unchanged by edits; import after hand edits does what its preview says; edits still there after reopening a store on disk.
- **UI test:** edit Lat Pulldown to 4 sets and see it on the day screen; build a day, add an exercise and start a workout from it; delete a day.
- **Manual test note** in the README, then a check on the iPhone in airplane mode.

## Left to the builder

File layout, wording, icons, exact button placement, and the current SwiftUI reorder API (check the docs first).
