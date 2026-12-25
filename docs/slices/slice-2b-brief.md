# Slice 2b brief: Plan editor

From the coordinator session, 2026-12-25. You are the worker for this slice. Read this brief, then `CLAUDE.md`, `docs/roadmap.md` and `docs/spec.md` (§3 data model, §4 item 2, §7 slice 2).

## Goal

The user can change the workout plan by hand, on the iPhone, without going through Muse. The spec's line: "add/edit/reorder plan days and exercises, sets, rep range, rest. I can build any workout by hand."

Typical use: Lat Pulldown goes from 3 sets to 4, or its rest from 90 s to 120 s, in a few taps. This slice was split out of slice 2; the user chose on 2026-12-25 to do it before slice 5 (demos).

## Blockers

None. It doesn't need the Watch registration, which stays an open follow-up in the roadmap.

**Do this first:** re-run the 3 UI tests on `main` before changing anything. They haven't been run since slice 4's last change (bigger rest bar buttons). Agree a simulator time with the user first (see Constraints).

## What exists (checked against the code on `191f4e0`)

- **Baseline:** `swift test` in `Packages/WorkoutCore` passes, 469 tests.
- **Models** (`Packages/WorkoutCore/Sources/WorkoutCore/Models/`):
  - `PlanDay`: name, sortOrder, notes, exercises (deleting a day deletes its `PlanExercise` rows).
  - `PlanExercise`: exercise, sortOrder, targetSets, repRangeLow/High (nil for cardio), restSeconds, notes, supersetGroup.
  - `Exercise`: the shared library entry. Plan days, logged workouts and sets all point at it.
  - These fields cover the goal, so no data-model change is expected.
- **Screens** (`App/Plan/`): `PlanHomeView` (day cards; the toolbar has Import and "+" for Empty Workout), `DayDetailView` (read-only list with a Start bar), `ExerciseRow`. Nothing in the plan is editable in the app today.
- **Exercise picker:** `App/Workout/ExercisePickerSheet.swift` is a searchable list of the library, used during a workout. It can't create a new exercise.
- **Active workouts are copies.** `WorkoutSession.start` copies the plan's targets into `WorkoutExercise`, so changes made during a workout never touch the plan, and plan edits don't change a workout already in progress.
- **Editing pattern to follow:** `Session/WorkoutSession+Editing.swift` has tested add, replace, remove and move functions for a workout, each saving straight away.
- **Plan import** (`Import/PlanImporter*.swift`): matches days and exercises by name (`NameKey`: ignores case and outer spaces), and replaces each day in the file completely. Its preview lists the changes first.

## Traps found in the code

1. **Renaming a day breaks the match with Muse.** If "Pull" becomes "Back day", Muse's next file with "Pull" adds a second day and leaves "Back day" in place.
2. **Two days with the same name** (ignoring case) would make import matching ambiguous. The editor should refuse it.
3. **Renaming an exercise reaches much further than the plan.** The name also shows in History, is how Muse imports match, and is how the thumbnail is found (`ExerciseSlug`). Editing the library entry is a different thing from editing its targets in one day.
4. **Deleting a day:** `Workout.planDay` has no inverse, so SwiftData won't clear the link. The importer clears it by hand (`PlanImporter+Apply.swift`, `removingMissingDays`). Share that logic, don't copy it. The deleted day can also still be open in `appState.planPath`, or be the source of the workout in progress.
5. **`PlanDay.sortOrder` is visible:** it's the "Day N" in the card and header, and picks the card's colour. Seeded days start at 1; exercise rows start at 0. Renumber after reordering or deleting.
6. **Cardio rows** have no rep range and show their notes (speed and incline) in place of the sets line.
7. **`supersetGroup`** has no editing UI. Keep its value when other fields change.
8. **An empty plan** becomes possible once days can be deleted. `PlanHomeView` has no empty state for it. The bundled plan isn't loaded again, because the `planSeeded` flag is already set.

## Decisions the user still has to make (brainstorm these; don't assume)

- **Hand edits and Muse:** an import replaces any day it contains, including hand edits to it. Is today's preview enough, or should it warn about days edited by hand? A warning would need the app to remember which days were edited, so point out any data-model cost.
- **Renaming:** allow it for days, given trap 1? Allow it for exercises at all, given trap 3?
- **New exercises:** can the user create one that isn't in the library (name, muscles, equipment, per side), or only pick existing ones?
- **How editing works:** an Edit button on the day screen, or tapping a row? Does each change save at once, or is there Save and Cancel?
- **Deleting:** confirm first, offer undo, or both? Plan imports have no undo today.
- **Limits:** the lowest and highest sets, reps and rest. The roadmap backlog has the same checks waiting for plan files (sets ≤ 0, negative rest, low > high, empty day name). Ask whether to apply the limits to imports here too.
- **Extras, only if the user wants them:** duplicate a day, superset editing, "save today's change to the plan" from a workout. Default to leaving them out.

## Constraints and lessons from earlier slices

- **Rules:** everything in `CLAUDE.md`. In particular: xcodegen only, never the `.pbxproj`; explain things in plain terms (the user is new to Swift); a manual test note for UI.
- **Work location:** this folder, on a branch `slice-2b-plan-editor`, not a separate worktree. Git-ignored files the build needs (`Local.xcconfig`, `history.json`, exercise images) exist only here.
- **Real data:** the iPhone holds the user's real plan and history. Editing the plan must never change or delete logged workouts or sets. Test destructive actions only with the `-uiTestInMemory` launch argument or an in-memory store.
- **If a data-model change turns out to be needed,** ask the user first. The phone's store is `WorkoutSchemaV2`, so it needs a new version and a tested migration. Never edit `WorkoutSchemaV1`.
- **Deleted models:** SwiftUI can redraw a view holding a deleted SwiftData model. Any view that takes a model must guard with `isAlive` (`App/Workout/PersistentModel+Alive.swift`). Slices 2 and 3 each crashed on this. This slice deletes days and rows while they are on screen, so it matters here most of all.
- **Logic goes in WorkoutCore** with Swift Testing tests: add, remove, reorder and renumber, delete a day with linked workouts, name clashes, limits, and an import after hand edits.
- **Simulators slow this Mac down.** Agree a time with the user before booting one, and shut it down straight after. Compile with a `generic/platform=...` destination when no running app is needed.
- **iPhone:** install, run and read logs through the Xcode MCP: `XcodeOpenWorkspace`, `XcodeSwitchRunDestination` to the user's iPhone, `RunProject`, `GetConsoleOutput`. XcodeBuildMCP here only drives simulators. Ask the user for phone screenshots; Claude can't capture the Mac screen.
- **Don't change:** Watch embedding stays off in `project.yml`, and the phone keeps auto-locking during a workout.
- **Commits:** end with the attribution lines the session's own instructions give.

## Process and skills (use them)

1. `superpowers:brainstorming`: the decisions above; design doc in `docs/superpowers/specs/`.
2. `superpowers:writing-plans`: plan in `docs/superpowers/plans/`.
3. `superpowers:subagent-driven-development`: a reviewer after every task, then a whole-branch review at the end.
4. Project skills, while writing and reviewing: **swiftui-pro** (forms, reordering), **swiftdata-pro** (relationships, deletes), **swift-testing-pro**. No new skill, tool or dependency is needed.
5. Context7 or Apple docs (`DocumentationSearch`) for current SwiftUI list editing and SwiftData APIs. Don't rely on memory.
6. `superpowers:systematic-debugging` for any bug.
7. `superpowers:finishing-a-development-branch`: merge to `main`, and ask before pushing.

## Done means

- On the iPhone, the user can add, reorder and delete plan days, and add, remove and reorder a day's exercises.
- They can change an exercise's sets, rep range and rest, and build a new day from scratch and start a workout from it.
- Edits survive closing the app and work in airplane mode.
- History is unchanged after plan edits, including after deleting a day that has logged workouts.
- A Muse import after hand edits does what the preview says.
- Unit and UI tests pass, and the README has a manual test note.
- `docs/spec.md` §7 notes slice 2b as built.
- Merged to `main`, with `docs/slices/slice-2b-handoff.md` written (see `docs/roadmap.md`).

## Out of scope (don't pull in)

- Demos (5), HealthKit (6), progress screens and the Live Activity (7), the Muse connector (8).
- Editing the plan on the Watch.
- Sending hand edits back to Muse: the user ruled out a "Copy for Muse" export, and Muse reads progress only through slice 8.
- The rest of the slice 3 and slice 4 backlog, unless the user asks.
