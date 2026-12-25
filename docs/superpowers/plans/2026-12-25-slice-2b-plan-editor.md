# Slice 2b Plan Editor Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The user can add, rename, reorder and delete plan days, and add, remove, reorder and retarget their exercises, on the iPhone.

**Architecture:** All changes go through a new tested `PlanEditor` in WorkoutCore that saves straight away, like `WorkoutSession+Editing.swift`. The app adds one sheet, presented from `RootView`, that opens either on the list of days or on one day.

**Tech Stack:** Swift 6, SwiftUI, SwiftData, Swift Testing, XCUITest, xcodegen.

**Spec:** `docs/superpowers/specs/2026-12-25-slice-2b-plan-editor-design.md`

## Global Constraints

- iOS 27.0, Apple frameworks only, works offline. No schema change: the store stays on `WorkoutSchemaV2`; never edit `WorkoutSchemaV1`.
- Never edit `.pbxproj`. New files need `xcodegen` run from the repo root.
- Logged workouts and sets are never changed or deleted by a plan edit. The only permitted change to a `Workout` is clearing `planDay` when its day is deleted.
- Limits: sets 1–10, reps 1–50, rest 0–600 s in 15 s steps. Not applied to imports.
- Names: trimmed, not empty, unique by `NameKey.key`.
- Numbering: `PlanDay.sortOrder` 1…n, `PlanExercise.sortOrder` 0…n−1.
- Every view that takes a model reads nothing from it unless `isAlive` (`App/Workout/PersistentModel+Alive.swift`).
- Errors go to `appState.report(error, while: "…")`.
- **Do not boot a simulator.** Compile the app with `xcodebuild -project Workout.xcodeproj -scheme Workout -destination 'generic/platform=iOS Simulator' build | xcbeautify`. The coordinator runs UI tests at a time agreed with the user.
- Out of scope: creating or renaming library exercises, editing notes or supersets, duplicating days, undo, import changes.
- Comments and doc comments in plain English, in the style of the surrounding files: the user is new to Swift.
- Commits end with `Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>`.

## Review Focus

1. The same exercise is in a day twice: removing or editing one row leaves the other alone. (Task 2)
2. The day being deleted has a workout in progress: the workout keeps its exercises, sets and title. (Task 1)
3. Muse's values are outside the limits (12 sets, 100 s rest): they stay until that value is changed. (Task 2)
4. Muse left two days with the same `sortOrder`: a reorder or delete still ends at 1…n in the order shown. (Task 1)
5. Every day is deleted, then one is added: it is Day 1, and the bundled plan doesn't come back. (Task 1)

---

### Task 1: Days in `PlanEditor`

**Files:**
- Create: `Packages/WorkoutCore/Sources/WorkoutCore/Plan/PlanEditor.swift`
- Create: `Packages/WorkoutCore/Sources/WorkoutCore/Plan/PlanEditorError.swift`
- Modify: `Packages/WorkoutCore/Sources/WorkoutCore/Import/PlanImporter+Apply.swift` (the `if removing` block and the `workouts` fetch)
- Test: `Packages/WorkoutCore/Tests/WorkoutCoreTests/PlanEditorDayTests.swift`

**Interfaces:**
- Consumes: `NameKey`, `PlanImporter.inPlanOrder(_:)`, test helpers `makeContext()` and `seedPlanData()`.
- Produces:

```swift
public enum PlanEditorError: Error, Equatable, LocalizedError {
    case emptyName                  // "Give the day a name."
    case nameTaken(String)          // "You already have a day called Pull." (the existing day's spelling)
}

@MainActor public enum PlanEditor {
    /// Checks a name without saving; returns it trimmed. `day` is the day being renamed, or nil for a new one.
    public static func validName(_ name: String, for day: PlanDay?, in context: ModelContext) throws -> String
    @discardableResult
    public static func addDay(named name: String, in context: ModelContext) throws -> PlanDay
    public static func rename(_ day: PlanDay, to name: String, in context: ModelContext) throws
    /// `days` is every day, in the new order.
    public static func setDayOrder(_ days: [PlanDay], in context: ModelContext) throws
    public static func deleteDay(_ day: PlanDay, in context: ModelContext) throws
    public static func linkedWorkoutCount(_ day: PlanDay, in context: ModelContext) throws -> Int
    /// Clears the workouts' link to `day`, then deletes it. Doesn't save or renumber. Shared with the importer.
    static func removeDay(_ day: PlanDay, workouts: [Workout], in context: ModelContext)
}
```

- [ ] **Step 1: Write the failing tests**, on a store seeded with `PlanImporter.seedIfEmpty` (days Pull, Push, Legs, Upper, Delts + Arms):

| Test | Assertions |
|---|---|
| `addDayGoesLast` | `addDay(named: "  Core ")` → name `"Core"`, `sortOrder == 6`, no exercises |
| `addDayRefusesBadNames` | `"  "` throws `.emptyName`; `" pull "` throws `.nameTaken("Pull")`; still 5 days |
| `renameTrimsAndSaves` | Pull → `" Back day "` gives `"Back day"`; exercises and `sortOrder` unchanged |
| `renameAllowsOwnNameInOtherCapitals` | Pull → `"PULL"` succeeds |
| `renameRefusesAnotherDaysName` | Pull → `"push"` throws `.nameTaken("Push")`; name is still `"Pull"` |
| `setDayOrderRenumbers` | reversed order → `sortOrder` 1…5 in the new order |
| `reorderFixesRepeatedNumbers` | set Push's `sortOrder` to 1, delete Legs → the rest are 1…4 in the order `inPlanOrder` showed |
| `deleteDayKeepsLoggedWorkouts` | start Pull, tick one set, finish, delete Pull → workout still there, `planDay == nil`, title `"Pull"`, same number of sets and exercises; no `PlanExercise` left with a nil day; library `Exercise` count unchanged; days are 1…4 |
| `deleteDayKeepsWorkoutInProgress` | start Pull, delete Pull → `WorkoutSession.unfinished` returns it with all its exercises and rows, `planDay == nil`; `WorkoutSession.tick` still works on a row given reps |
| `deleteDayLeavesOtherDaysLinks` | a Push workout keeps `planDay` when Pull is deleted |
| `linkedWorkoutCountCounts` | 2 for a day with two workouts, 0 for another |
| `addAfterDeletingEveryDay` | delete all five, add `"Core"` → `sortOrder == 1`; `LaunchSetup.seedPlanIfNeeded` with its flag already set adds nothing |

- [ ] **Step 2: Run** `cd Packages/WorkoutCore && swift test --filter PlanEditorDayTests`. Expected: fails to compile, `PlanEditor` not found.
- [ ] **Step 3: Implement** the interface. Each public function that changes data ends in one `context.save()`; if it throws, call `context.rollback()` and rethrow, as `PlanImporter.apply` does. Save any pending edits before the first change, so a rollback can't lose them.
- [ ] **Step 4: Make `PlanImporter.apply` call `removeDay`** in place of its own loop. Its behaviour, including not renumbering, doesn't change.
- [ ] **Step 5: Run** `swift test`. Expected: all pass (469 existing plus the new ones).
- [ ] **Step 6: Commit** `Add plan day editing to WorkoutCore`.

### Task 2: Exercises and targets in `PlanEditor`

**Files:**
- Create: `Packages/WorkoutCore/Sources/WorkoutCore/Plan/PlanEditor+Exercises.swift`
- Create: `Packages/WorkoutCore/Sources/WorkoutCore/Plan/PlanLimits.swift`
- Test: `Packages/WorkoutCore/Tests/WorkoutCoreTests/PlanEditorExerciseTests.swift`

**Interfaces:**
- Consumes: `PlanEditor` from Task 1 and its save-or-rollback helper.
- Produces:

```swift
public enum PlanLimits {
    public static let sets = 1...10
    public static let reps = 1...50
    public static let restSeconds = 0...600
    public static let restStep = 15
    public static let defaultSets = 3
    public static let defaultReps = 8...12
}

extension PlanEditor {
    @discardableResult
    public static func addExercise(_ exercise: Exercise, to day: PlanDay, in context: ModelContext) throws -> PlanExercise
    public static func remove(_ item: PlanExercise, in context: ModelContext) throws
    /// `items` is every exercise of the day, in the new order.
    public static func setExerciseOrder(_ items: [PlanExercise], in context: ModelContext) throws
    // Each clamps to PlanLimits and changes only its own field.
    public static func setSets(_ sets: Int, for item: PlanExercise, in context: ModelContext) throws
    public static func setRest(seconds: Int, for item: PlanExercise, in context: ModelContext) throws
    public static func setLowestReps(_ reps: Int, for item: PlanExercise, in context: ModelContext) throws   // raises high if needed
    public static func setHighestReps(_ reps: Int, for item: PlanExercise, in context: ModelContext) throws  // lowers low if needed
    public static func addRepRange(to item: PlanExercise, in context: ModelContext) throws                   // 8–12
}
```

If only one end of a rep range is stored, setting the other end fills in the missing one with the same clamp rule.

- [ ] **Step 1: Write the failing tests:**

| Test | Assertions |
|---|---|
| `addStrengthExercise` | last in Pull, `targetSets == 3`, reps 8 and 12, rest = the exercise's `defaultRestSeconds`, notes `""`, `supersetGroup == nil` |
| `addCardioExercise` | `targetSets == 1`, both reps nil |
| `removeRenumbers` | remove Pull's second row → `sortOrder` 0…n−1, the library exercise still exists |
| `removeOneOfTwoSameExercises` | add Lat Pulldown again, remove the added row → the original row and its targets are unchanged |
| `setExerciseOrderRenumbers` | reversed order → `sortedExercises` is reversed, 0…n−1 |
| `setsClamp` | 4 → 4; 0 → 1; 11 → 10 |
| `restClamps` | 120 → 120; −15 → 0; 615 → 600 |
| `lowestRepsPushHighest` | range 8–12, lowest 15 → 15–15 |
| `highestRepsPullLowest` | range 8–12, highest 6 → 6–6 |
| `repsClamp` | lowest 0 → 1; highest 51 → 50 |
| `addRepRangeSets8To12` | nil/nil → 8 and 12 |
| `editsKeepOtherFields` | item with `supersetGroup = 2`, notes `"slow"`, 12 sets, rest 100: `setLowestReps(9)` leaves those four values as they were |
| `editsDontTouchWorkoutInProgress` | start Pull, then set sets, remove a row, add a row → the workout's exercises, `targetSets` and set count are unchanged |
| `newDayCanBeTrained` | `addDay`, `addExercise` twice, `WorkoutSession.start(day:)` → 2 exercises with 3 sets each (use two exercises with `isUnilateral == false`) |
| `importAfterHandEditsDoesWhatPreviewSays` | set Lat Pulldown to 4 sets, preview the seed file → Pull is in `changedDays` with `"Lat Pulldown: 4→3 sets"`; apply → 3 sets, and a second preview has `hasChanges(removingMissing: false) == false` |
| `editsSurviveReopening` | store at a temporary URL via `WorkoutStore.makeContainer(url:)`; add a day with an exercise and 4 sets; open a second container on the same URL → all there |

- [ ] **Step 2: Run** `swift test --filter PlanEditorExerciseTests`. Expected: fails to compile.
- [ ] **Step 3: Implement** the interface.
- [ ] **Step 4: Run** `swift test`. Expected: all pass.
- [ ] **Step 5: Commit** `Add plan exercise editing to WorkoutCore`.

### Task 3: Edit a day on the phone

**Files:**
- Create: `App/Plan/Editor/PlanEditorTarget.swift`, `PlanEditorSheet.swift`, `DayEditorView.swift`, `DayNameField.swift`, `PlanExerciseEditorView.swift`
- Modify: `App/Workout/AppState.swift`, `App/RootView.swift`, `App/Plan/DayDetailView.swift`

**Interfaces:**
- Consumes: everything in Tasks 1 and 2; `ExercisePickerSheet(title:pick:)`; `PlanSummary.setsLine(for:)` and `formatRest(seconds:)`.
- Produces: `enum PlanEditorTarget: Identifiable { case plan; case day(PlanDay) }`; `AppState.planEditor: PlanEditorTarget?`; `PlanEditorSheet(target:)`; `DayEditorView(day:)`.

- [ ] **Step 1: `AppState`.** Add `planEditor`. `openImport` also holds the file while `planEditor != nil`.
- [ ] **Step 2: `RootView`.** Present `PlanEditorSheet` with `.sheet(item:)`, `onDismiss: appState.openPendingImportIfAny`. Its own error alert is off while `planEditor != nil`.
- [ ] **Step 3: `PlanEditorSheet`.** A `NavigationStack` with a Done button (`.confirmationAction`), `.workoutErrorAlert()`, lime tint and dark background like `ImportSheet`. `.day` shows `DayEditorView`. `.plan` shows an empty list until Task 4.
- [ ] **Step 4: `DayEditorView`**, a `List` titled "Edit Day":
  - Name section: `DayNameField`, footer "Muse matches days by name. If you rename a day, a Muse file with the old name adds it as a second day."
  - Exercises section: each row shows the name and `setsLine`, and links to `PlanExerciseEditorView`. `.onMove` → `setExerciseOrder`; swipe Remove → `remove`, with no confirmation. "Add Exercise" opens the picker, then `addExercise`.
- [ ] **Step 5: `DayNameField`.** Edits its own copy of the text. Saves with `PlanEditor.rename` on Return, on losing focus, and when the screen goes away. While the text is invalid, shows the `PlanEditorError` message in red under the field and saves nothing; leaving keeps the old name.
- [ ] **Step 6: `PlanExerciseEditorView`.** Titled with the exercise's name. `Stepper`s "Sets", "Lowest reps", "Highest reps", "Rest" (step 15, shown as m:ss) within `PlanLimits`; each step calls its setter. Cardio hides both rep steppers. A strength exercise with no rep range shows "Add Rep Range" in their place.
- [ ] **Step 7: `DayDetailView`.** Toolbar button "Edit Day" (pencil) sets `appState.planEditor = .day(day)`. With no exercises, show "No exercises yet" in the list's place.
- [ ] **Step 8:** Add a `#Preview` for each new screen, using `PreviewPlan`. Run `xcodegen`, then the compile command. Expected: build succeeds with no new warnings.
- [ ] **Step 9: Commit** `Add the day editor`.

### Task 4: Edit the list of days

**Files:**
- Create: `App/Plan/Editor/PlanDaysEditorView.swift`, `App/Plan/EmptyPlanView.swift`, `App/Plan/Editor/AddDayAlert.swift`
- Modify: `App/Plan/Editor/PlanEditorSheet.swift`, `App/Plan/PlanHomeView.swift`

**Interfaces:**
- Consumes: Task 1's day functions; `DayEditorView(day:)`; `AppState.planEditor`; `ImportRequest()`.
- Produces: `PlanDaysEditorView()`; `EmptyPlanView()`; `View.addDayAlert(isPresented:)`.

- [ ] **Step 1: `PlanDaysEditorView`**, a `List` titled "Edit Plan". Days come from `@Query` through `isAlive` and `PlanImporter.inPlanOrder`. Each row shows "Day N · Name" and the number of exercises, and pushes `DayEditorView`. `.onMove` → `setDayOrder`. "Add Day" shows the alert.
- [ ] **Step 2: Deleting.** Swipe Delete asks in a confirmation dialog: title "Delete Pull?", message "Its 10 exercises leave the plan. Your 6 logged workouts stay in History." Use singular forms for 1, and leave out the second sentence for 0 workouts. Confirm calls `deleteDay`. Keep what the dialog shows in plain values, not read from the model, since the day may be gone while the dialog closes. If the deleted day is in `appState.planPath`, remove it.
- [ ] **Step 3: `AddDayAlert`.** An alert with a text field, Add and Cancel. A bad name shows the `PlanEditorError` message through `appState.report`-style text and keeps what was typed when the user tries again.
- [ ] **Step 4: `PlanHomeView`.** Toolbar button "Edit Plan" (pencil, `.topBarLeading`) sets `planEditor = .plan`. With no days, show `EmptyPlanView` ("No workout days", with "Add Day" and "Import from Muse") in place of the week strip, the "Workouts" heading and the cards. The greeting stays.
- [ ] **Step 5:** Previews, `xcodegen`, compile as in Task 3. Expected: build succeeds with no new warnings.
- [ ] **Step 6: Commit** `Add the plan editor's list of days`.

### Task 5: UI tests and docs

**Files:**
- Create: `UITests/PlanEditorUITests.swift`
- Modify: `README.md`, `docs/spec.md` §7

- [ ] **Step 1: UI tests**, launched with `-uiTestInMemory`:
  - `testChangeSets`: open Day 1, Edit Day, Lat Pulldown, tap the Sets stepper's + once, go back, Done → the day screen's Lat Pulldown row contains "4 sets".
  - `testBuildDayAndTrain`: Edit Plan, Add Day "Core", open it, Add Exercise, pick Lat Pulldown, Done → open the "Day 6 · Core" card, Start Workout → the workout screen shows Lat Pulldown.
  - `testDeleteDay`: Edit Plan, swipe Pull, Delete, confirm, Done → "Day 1 · Push" exists and no card contains "Pull".
- [ ] **Step 2: Compile them** with `xcodebuild … build-for-testing` on the generic destination. Expected: succeeds. The coordinator runs them.
- [ ] **Step 3: README.** Add "Manual test — slice 2b" in the style of the other lists: change sets and rest in airplane mode and reopen the app; reorder days and exercises; build a day and train from it; delete a day with logged workouts and check History; edit a day while its workout is open; rename a day to a taken name; import a Muse plan after hand edits.
- [ ] **Step 4: `docs/spec.md` §7.** Under slice 2, add a "*Slice 2b as built*" note in the style of the slice 3 note, linking the design.
- [ ] **Step 5: Commit** `Slice 2b: UI tests and docs`.

## After the tasks (coordinator)

Whole-branch review; UI tests on the simulator at a time agreed with the user; install and check on the iPhone; `docs/slices/slice-2b-handoff.md`; merge to `main`; ask before pushing.
