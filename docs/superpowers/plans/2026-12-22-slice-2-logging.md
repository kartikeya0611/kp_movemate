# Slice 2 — Logging Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Log real gym sessions on the iPhone: start a plan day (or an empty workout), tick prefilled sets in a Hevy-style scrolling list with a phone rest countdown, finish, and browse/edit/delete workouts in History; Muse's history loads once so "Previous" numbers exist.

**Architecture:** The in-progress workout lives in SwiftData from Start (schema V2 adds `WorkoutExercise` and `WorkoutSet.rowOrder`). All session rules — start, prefill, tick, rest rules, renumbering, finish, history import, week counting — are `@MainActor` functions in `Packages/WorkoutCore`, unit-tested with `swift test`. The iOS app is thin SwiftUI over them, plus an `@Observable RestController` for the countdown and local notifications.

**Tech Stack:** Swift 6.4 (Swift 6 mode), SwiftUI, SwiftData (versioned schema + lightweight migration), UserNotifications, Swift Testing, XCTest UI tests, xcodegen 2.49, Xcode 27.3.

**Spec:** `docs/superpowers/specs/2026-12-22-slice-2-logging-design.md` (read it; this plan argues from it). Product spec: `docs/spec.md`. Slice 1 design for conventions: `docs/superpowers/specs/2026-12-22-slice-1-skeleton-design.md`.

## Global Constraints

- iOS `27.0`; package platforms unchanged (`.iOS("27.0"), .watchOS("27.0"), .macOS("15.0")`).
- No third-party dependencies, no network at runtime, works fully in airplane mode.
- Public repo: never commit `data/seed/history.json`, `data/exercise-images/*.jpg`, `Local.xcconfig`, or personal lift numbers (test fixtures use invented numbers).
- Edit `project.yml`, never `.pbxproj`; run `xcodegen` after every `project.yml` change.
- Weights kg `Double`, reps `Int`, `setIndex` 0-based in storage, shown +1.
- Unilateral: one set = an L row and an R row sharing `setIndex`; rest starts after the R row.
- In-gym changes never modify `PlanDay`/`PlanExercise`.
- Every user action in the active workout ends with `context.save()` (crash safety).
- Dark theme, lime `Theme.lime`; reuse `Theme`, `ExerciseImage`, `PlanSummary.formatRest`. No MoveMate/Hevy/Strong names or assets.
- Use project skills: swiftdata-pro (Tasks 1–6), swift-testing-pro (all tests), swiftui-pro (Tasks 8–11), swift-concurrency-pro (Task 9). Use Context7 for any API not already in the code.
- WorkoutCore tests: `cd Packages/WorkoutCore && swift test 2>&1 | xcbeautify`. Simulator: XcodeBuildMCP (`session_show_defaults` first), scheme `Workout`.
- The user is new to Swift: any step they must click in Xcode is written out exactly.
- Commit messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. **Upgrading the slice 1 store on the phone** must keep the 5 days / 36 exercises; a failed migration must show an error, never wipe. Test: `MigrationTests.v1StoreOpensWithV2` (Task 1).
2. **Unilateral exercise whose history has no sides** (all imported history) must prefill both L and R rows. Test: `PrefillTests.nilSideHistoryFillsBothSides` (Task 4).
3. **App killed right after a tick** must keep the tick: the tick is saved, not left in memory. Test: `WorkoutSessionTests.tickIsSavedToStore` (Task 5).
4. **Finishing with zero ticked sets** must not create an empty History entry. Test: `WorkoutSessionTests.finishWithNothingTickedThrows` (Task 5).
5. **A Sunday-23:30 workout** counts in that Monday–Sunday week, not the next. Test: `WeekProgressTests.sundayNightCountsInItsWeek` (Task 7).

---

### Task 1: Schema V2, migration, container wiring

**Files:**
- Create: `Packages/WorkoutCore/Sources/WorkoutCore/Models/WorkoutExercise.swift`
- Create: `Packages/WorkoutCore/Sources/WorkoutCore/Models/WorkoutSchemaV1.swift` (frozen V1 copies)
- Modify: `Packages/WorkoutCore/Sources/WorkoutCore/Models/WorkoutSchema.swift`, `Workout.swift`, `WorkoutSet.swift`, `Exercise.swift`
- Modify: `App/WorkoutApp.swift`; Create: `App/StoreErrorView.swift`
- Modify: `Packages/WorkoutCore/Tests/WorkoutCoreTests/TestSupport.swift`
- Test: `Packages/WorkoutCore/Tests/WorkoutCoreTests/MigrationTests.swift`

**Interfaces:**
- Produces:
  - `@Model public final class WorkoutExercise { id: UUID; workout: Workout?; exercise: Exercise?; sortOrder: Int; targetSets: Int; repRangeLow: Int?; repRangeHigh: Int?; restSeconds: Int; notes: String; supersetGroup: Int?; sets: [WorkoutSet] /* cascade, inverse \WorkoutSet.workoutExercise */; var sortedSets: [WorkoutSet] /* by rowOrder */ }` with `init(exercise:sortOrder:targetSets:repRangeLow:repRangeHigh:restSeconds:notes:supersetGroup: = nil)`.
  - `Workout.exercises: [WorkoutExercise] = []` (cascade, inverse `\WorkoutExercise.workout`), `Workout.sortedExercises: [WorkoutExercise]`, `Workout.isFinished: Bool`.
  - `WorkoutSet.workoutExercise: WorkoutExercise?`, `WorkoutSet.rowOrder: Int = 0`, `WorkoutSet.isCompleted: Bool`.
  - `WorkoutSchemaV1` (version 1.0.0, nested frozen `@Model` classes with the exact slice 1 properties), `WorkoutSchemaV2` (2.0.0, the live classes incl. `WorkoutExercise`), `WorkoutMigrationPlan.stages == [.lightweight(fromVersion: V1, toVersion: V2)]`, `WorkoutSchema.models == WorkoutSchemaV2.models`.
  - `public enum WorkoutStore { static func makeContainer(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer }` — `Schema(versionedSchema: WorkoutSchemaV2.self)` + `migrationPlan: WorkoutMigrationPlan.self`.
  - Test helper `makeContext()` now uses `WorkoutStore.makeContainer(inMemory: true)`.

- [ ] **Step 1: Write failing tests** in `MigrationTests.swift`:
  - `v1StoreOpensWithV2`: create a temp-dir URL; open `ModelContainer(for: Schema(versionedSchema: WorkoutSchemaV1.self), configurations: ModelConfiguration(url: url))`; insert a `WorkoutSchemaV1.PlanDay(name: "Pull", sortOrder: 1, notes: nil)` with one `WorkoutSchemaV1.PlanExercise` pointing at a `WorkoutSchemaV1.Exercise(name: "Lat Pulldown", …)`; save; release the container. Open `WorkoutStore.makeContainer(url: url)`; `#expect` 1 `PlanDay` named "Pull", 1 `Exercise`, its `sortedExercises.first?.exercise?.name == "Lat Pulldown"`, and 0 `Workout`.
  - `workoutDeleteCascades`: insert a `Workout` with one `WorkoutExercise` holding 2 `WorkoutSet`s (each also in `workout.sets`); delete the workout; save; `#expect` 0 `WorkoutExercise` and 0 `WorkoutSet`.
  - `cardioKindIsCaseInsensitive`: `Exercise(primaryMuscles: [" Cardio "], …).kind == .cardio`.
- [ ] **Step 2: Run** `swift test` — expect compile failure (types missing).
- [ ] **Step 3: Implement.** Copy the slice 1 model bodies into `WorkoutSchemaV1` as nested `@Model final class`es (same names, same properties, same relationship attributes; `models` lists the nested types). Add `WorkoutExercise`, the new properties, `WorkoutSchemaV2`, the lightweight stage, `WorkoutStore.makeContainer`. `Exercise.kind` compares trimmed, lowercased muscles.
- [ ] **Step 4: Run** `swift test` — all green (existing tests too).
- [ ] **Step 5: Wire the app.** `WorkoutApp` builds the container once with `WorkoutStore.makeContainer(inMemory: ProcessInfo.processInfo.arguments.contains("-uiTestInMemory"))`; on throw, log with `Logger.seeding` and show `StoreErrorView(message:)` ("Your data couldn't be opened. Nothing was deleted. Please send this to Claude:" + error text). Never delete the store. `PreviewPlan` uses `WorkoutStore.makeContainer(inMemory: true)`.
- [ ] **Step 6: Build** for the iOS simulator with XcodeBuildMCP; launch; the plan still shows. Install over the existing simulator app (don't erase it first) to exercise the upgrade path.
- [ ] **Step 7: Commit** "Add schema V2 with WorkoutExercise and a migration plan".

### Task 2: Import hygiene and HistoryImporter

**Files:**
- Modify: `Packages/WorkoutCore/Sources/WorkoutCore/Import/PlanImporter.swift`
- Create: `Packages/WorkoutCore/Sources/WorkoutCore/Import/HistoryFile.swift`, `HistoryImporter.swift`
- Test: `Tests/WorkoutCoreTests/HistoryImporterTests.swift`, add to `PlanImporterTests.swift`

**Interfaces:**
- Consumes: Task 1 models.
- Produces:
  - `public struct HistoryFile: Decodable, Sendable { version: Int; workouts: [HistoryWorkoutDTO]; static func decode(from: Data) throws -> HistoryFile }` (throws `PlanImportError` like `PlanFile.decode`).
  - `HistoryWorkoutDTO { date: String /* yyyy-MM-dd */; title: String; planDay: String?; durationMin: Int?; source: String; sets: [HistorySetDTO] }`
  - `HistorySetDTO { exercise: String; setIndex: Int; weightKg: Double?; reps: Int?; side: Side?; durationMin: Double?; speedKmh: Double?; inclineLevel: Double? }`
  - `@MainActor public enum HistoryImporter { @discardableResult static func importHistory(context: ModelContext, data: Data, calendar: Calendar = .current) throws -> Int /* workouts added */ }`
  - `PlanImporter` and `HistoryImporter` match names via one helper `NameKey.key(_ name: String) -> String` (trimmed + lowercased), in `Import/NameKey.swift`.

- [ ] **Step 1: Write failing tests** (inline JSON with **invented** numbers; never copy `history.json`):
  - `importsWorkoutsAndSets`: 2 workouts (one `"planDay": "Pull"`, one `null`), 3 strength sets + 1 cardio set → returns 2; 2 `Workout`s; each has `WorkoutExercise`s in first-appearance order with `targetSets` = set count; `source == .movemate`; `startedAt` hour == 12 in `calendar`; `finishedAt == startedAt + durationMin*60`; all sets `completedAt == startedAt`; `rowOrder` = position within the exercise; cardio `inclinePercent == inclineLevel`, `durationMinutes`, `speedKmh` copied.
  - `matchesPlanDayAndExerciseByTrimmedName`: seed the real plan, import `"planDay": " pull "` and `"exercise": "lat pulldown "` → `workout.planDay?.name == "Pull"`, exercise count stays 36.
  - `unknownExerciseIsCreated`: `"exercise": "Zercher Squat"` → new `Exercise` with `equipment == "other"`, `primaryMuscles == []`, `defaultRestSeconds == 90`.
  - `importingTwiceAddsNothing`: second call returns 0, counts unchanged.
  - `badDateNamesTheField`: `"date": "18/12/2026"` throws `PlanImportError.invalidFile(field: "workouts[0].date", reason: "expected yyyy-MM-dd")`; nothing inserted.
  - `realHistoryFileIfPresent` — `.enabled(if: FileManager.default.fileExists(atPath: <repo>/data/seed/history.json))`: imports 3 workouts / 65 sets.
  - In `PlanImporterTests`: `trimsNames` — exercise `" Lat Pulldown "` is stored as `"Lat Pulldown"`.
- [ ] **Step 2: Run** — fail.
- [ ] **Step 3: Implement.** Validate the whole file (dates, exercise names non-empty) before inserting. A `planDay` name with no matching day → `nil` (ad hoc). Duplicate check: an existing `Workout` with the same `startedAt` and `title`. `source` via `WorkoutSource(rawValue:) ?? .museImport`. Set both `set.workout` and `set.workoutExercise`. Save once.
- [ ] **Step 4: Run** — green.
- [ ] **Step 5: Commit** "Add history import and trim imported names".

### Task 3: Launch flags and bundling history.json

**Files:**
- Create: `Packages/WorkoutCore/Sources/WorkoutCore/Import/LaunchSetup.swift`
- Modify: `App/RootView.swift`, `project.yml`
- Test: `Tests/WorkoutCoreTests/LaunchSetupTests.swift`

**Interfaces:**
- Consumes: `PlanImporter.seedIfEmpty`, `HistoryImporter.importHistory`.
- Produces: `@MainActor public enum LaunchSetup { static let planSeededKey = "planSeeded"; static let historyLoadedKey = "historyLoaded"; static func seedPlanIfNeeded(context:defaults:planData:) throws; static func loadHistoryIfNeeded(context:defaults:historyData: Data?) throws }`

- [ ] **Step 1: Write failing tests** (each uses `UserDefaults(suiteName: UUID().uuidString)!`):
  - `freshInstallSeedsAndSetsFlag`: flag false, empty store → 5 days, flag true.
  - `existingPlanJustSetsFlag`: one `PlanDay` already stored, flag false → no seeding (still 1 day), flag true.
  - `flagSetSkipsSeedingEvenWhenEmpty`: flag true, empty store → 0 days.
  - `historyLoadsOnceThenFlag`: run twice with the same data → workouts added once, flag true.
  - `missingHistoryLeavesFlagFalse`: `historyData: nil` → flag false (a later build that bundles the file still loads it).
  - `failedHistoryLeavesFlagFalse`: bad JSON throws, flag false.
- [ ] **Step 2: Run** — fail. **Step 3: Implement.** **Step 4: Run** — green.
- [ ] **Step 5: Bundle the file.** In `project.yml` under the `Workout` target sources add `- path: data/seed/history.json` with `buildPhase: resources` and `optional: true`. Run `xcodegen`. `RootView.task` calls `seedPlanIfNeeded` then `loadHistoryIfNeeded` (history from `Bundle.main.url(forResource: "history", withExtension: "json")`), each in its own `do/catch` logging via `Logger.seeding`. Skip history when launched with `-uiTestInMemory`.
- [ ] **Step 6: Verify** on the simulator: build, launch; temporarily confirm in the console log that history loaded (no error line). Then `mv data/seed/history.json /tmp/h.json && xcodegen` → build succeeds → move it back, `xcodegen`.
- [ ] **Step 7: Commit** "Use launch flags for seeding and load bundled history once".

### Task 4: Prefill

**Files:**
- Create: `Packages/WorkoutCore/Sources/WorkoutCore/Session/Prefill.swift`, `Session/SetValues.swift`
- Test: `Tests/WorkoutCoreTests/PrefillTests.swift`, helpers in `TestSupport.swift`

**Interfaces:**
- Produces:
  - `public struct SetValues: Equatable, Sendable { weightKg: Double?; reps: Int?; durationMinutes: Double?; speedKmh: Double?; inclinePercent: Double?; static let empty }`
  - `@MainActor public enum Prefill`:
    - `static func previousSets(for exercise: Exercise, in context: ModelContext) throws -> [WorkoutSet]` — completed sets of that exercise from the most recent **finished** workout (by `startedAt`) that has any; `[]` if none.
    - `static func values(setIndex: Int, side: Side?, setType: SetType, from previous: [WorkoutSet]) -> SetValues` — rules below.
    - `nonisolated static func previousText(_ values: SetValues, kind: ExerciseKind) -> String` — `"70×10"`, `"72.5×8"`, `"BW×12"` (nil weight), cardio `"15 min · 5.5"`, `"—"` when empty.
  - Test helper `@MainActor func logWorkout(_ ctx: ModelContext, exercise: Exercise, startedAt: Date, sets: [(Int, Side?, SetType, Double?, Int?)], finished: Bool = true) -> Workout`.
- Rules for `values`: warm-up rows match previous warm-ups by `setIndex`, else `.empty`. Working rows: previous `.normal`/`.drop` set with same `setIndex` and same `side`; else same `setIndex` with `side == nil`; else the last working set (highest `setIndex`); else `.empty`. Cardio (previous sets carry `durationMinutes`): same index, else last.

- [ ] **Step 1: Write failing tests:** `sameIndexMatches`, `fewerPreviousSetsUsesLast` (prev 2 sets, row index 2 → prev index 1), `nilSideHistoryFillsBothSides`, `sideSpecificWinsOverNil`, `warmupsNotUsedForWorkingRows`, `unfinishedWorkoutIgnored`, `adHocWorkoutCounts`, `mostRecentWorkoutWins` (two finished workouts, later `startedAt` wins), `cardioValues`, `noHistoryIsEmpty`, `previousTextFormats` (all five formats above).
- [ ] **Step 2–4:** run (fail), implement (fetch finished workouts sorted by `startedAt` desc, filter in memory — the dataset is small), run (green).
- [ ] **Step 5: Commit** "Add prefill from the most recent session".

### Task 5: Session lifecycle — start, tick, finish

**Files:**
- Create: `Packages/WorkoutCore/Sources/WorkoutCore/Session/WorkoutSession.swift`, `Session/RestRules.swift`
- Test: `Tests/WorkoutCoreTests/WorkoutSessionTests.swift`

**Interfaces:**
- Consumes: `Prefill`, Task 1 models.
- Produces (`@MainActor public enum WorkoutSession`, every mutating function saves the context):
  - `static func unfinished(in: ModelContext) throws -> Workout?`
  - `static func start(day: PlanDay, at: Date, in: ModelContext) throws -> Workout` — throws `WorkoutSessionError.alreadyInProgress` if `unfinished` exists. Copies each `PlanExercise` into a `WorkoutExercise`; creates rows via `makeRows`.
  - `static func startEmpty(at: Date, in: ModelContext) throws -> Workout` — title `"Workout"`, `planDay == nil`, same guard.
  - `static func makeRows(for item: WorkoutExercise, setIndex: Int, setType: SetType = .normal, rowOrder: Int, in: ModelContext) throws -> [WorkoutSet]` — 2 rows (`.left`, `.right`) if unilateral, else 1; prefilled via `Prefill`; `targetRestSeconds = item.restSeconds`; linked to both `item` and `item.workout`. Cardio items get `targetSets` rows (1 in the seed plan).
  - `static func tick(_ set: WorkoutSet, at: Date, in: ModelContext) throws -> Int?` — sets `completedAt`; records actual rest on the previously ticked set (below); returns `RestRules.restSeconds(afterTicking:)`.
  - `static func untick(_ set: WorkoutSet, in: ModelContext) throws`
  - `static func finish(_ workout: Workout, at: Date, in: ModelContext) throws` — throws `.nothingLogged` if no ticked rows; otherwise deletes unticked rows and exercises left empty, sets `finishedAt`, `durationMinutes = Int((at - startedAt)/60 rounded)`.
  - `static func discard(_ workout: Workout, in: ModelContext) throws`
  - `public enum WorkoutSessionError: Error, Equatable { case alreadyInProgress, nothingLogged }`
  - `public enum RestRules { static func restSeconds(afterTicking set: WorkoutSet) -> Int? }` — nil when `side == .left`, `setType == .drop`, exercise is cardio, or rest ≤ 0; else `set.workoutExercise?.restSeconds`.
- Actual rest: the previous ticked set = the workout's ticked set with the latest `completedAt` before this tick, ignoring the `.left` row of the same `setIndex` in the same item. Its `actualRestSeconds = seconds between`, or nil if > 900.

- [ ] **Step 1: Write failing tests** (seed the real plan; "Pull" day):
  - `startCopiesPlan`: 10 `WorkoutExercise`s in plan order with copied targets; Lat Pulldown 3 rows; Single-Arm Cable Lat Pulldown 4 rows (2 × L/R, `setIndex` 0,0,1,1); treadmill 1 row; no row ticked; `PlanDay` exercises unchanged (count 10, first target sets 3).
  - `startWhileUnfinishedThrows`.
  - `startPrefillsFromHistory`: a finished Lat Pulldown workout 70×10 → new row 0 has 70/10.
  - `tickIsSavedToStore`: tick, then a **new** `ModelContext(container)` fetches the set with `completedAt != nil`.
  - `tickLeftStartsNoRestRightDoes` (nil, then 90), `dropSetStartsNoRest`, `cardioStartsNoRest`.
  - `actualRestRecorded` (ticks 120 s apart → 120), `actualRestOverFifteenMinutesIsNil`, `leftToRightGapNotRecorded`.
  - `finishDeletesUntickedAndEmpty`: tick 2 Lat Pulldown rows, finish 30 min later → 1 `WorkoutExercise`, 2 sets, `durationMinutes == 30`, `isFinished`.
  - `finishWithNothingTickedThrows` (`.nothingLogged`, workout still unfinished).
  - `discardDeletesEverything`.
- [ ] **Step 2–4:** run (fail), implement, run (green).
- [ ] **Step 5: Commit** "Add workout session start, tick and finish".

### Task 6: Session editing — add, replace, remove, move, set types

**Files:**
- Modify: `Packages/WorkoutCore/Sources/WorkoutCore/Session/WorkoutSession.swift` (or `WorkoutSession+Editing.swift`)
- Test: `Tests/WorkoutCoreTests/WorkoutEditingTests.swift`

**Interfaces:**
- Produces (on `WorkoutSession`, all save):
  - `static func addExercise(_ exercise: Exercise, to: Workout, in:) throws -> WorkoutExercise` — appended last; `targetSets` 3 (1 if cardio); `restSeconds = exercise.defaultRestSeconds`; rep range nil; rows prefilled.
  - `static func addSet(to item: WorkoutExercise, completedAt: Date? = nil, in:) throws` — next working `setIndex`; values copied from the last working row if it has any, else prefill; `completedAt` passed through (edit mode passes the workout's `startedAt`).
  - `static func replaceExercise(_ item: WorkoutExercise, with: Exercise, in:) throws` — keeps the number of working set indexes, deletes all rows, re-creates prefilled rows for the new exercise (L/R if it is unilateral), `restSeconds = exercise.defaultRestSeconds`, keeps `sortOrder`.
  - `static func remove(_ item: WorkoutExercise, in:) throws` — deletes it and closes `sortOrder` gaps.
  - `static func move(_ item: WorkoutExercise, by offset: Int, in:) throws` — swaps with the neighbour; no-op at the ends.
  - `static func setType(_ type: SetType, for set: WorkoutSet, in:) throws` — applies to both rows of an L/R pair, then `renumber`.
  - `static func deleteSet(_ set: WorkoutSet, in:) throws` — deletes the row and its L/R partner, then `renumber`.
  - `static func renumber(_ item: WorkoutExercise)` — in `rowOrder`: working rows (`.normal`/`.drop`) get 0,1,2… and warm-ups get their own 0,1,2…; a `.right` row directly after a `.left` row shares its index; `rowOrder` compacted to 0…n−1.
- Set label helper: `nonisolated public static func setLabel(_ set: WorkoutSet) -> String` → `"W"`, `"D"`, `"1"`, `"1 L"`, `"1 R"` (in `Session/SetLabel.swift`).

- [ ] **Step 1: Write failing tests:** `addExerciseDefaults`, `addCardioExerciseOneRow`, `addSetCopiesRowAbove`, `addSetInEditModeIsTicked`, `replaceKeepsSetCountAndPlanUntouched` (Lat Pulldown → Pull-Up; plan day's first exercise is still Lat Pulldown), `replaceWithUnilateralMakesPairs`, `removeClosesGaps`, `moveUpDownAndEnds`, `warmupDoesNotShiftWorkingIndexes` (mark row 0 warm-up in a 3-set exercise → labels `W, 1, 2`, working indexes 0,1), `deleteSetDeletesPairAndRenumbers`, `setLabels`.
- [ ] **Step 2–4:** run (fail), implement, run (green).
- [ ] **Step 5: Commit** "Add in-session editing: add, replace, remove, move, set types".

### Task 7: RestTimer, workout summary, week progress

**Files:**
- Create: `Packages/WorkoutCore/Sources/WorkoutCore/Session/RestTimer.swift`, `Display/WorkoutSummary.swift`, `Display/WeekProgress.swift`
- Test: `RestTimerTests.swift`, `WorkoutSummaryTests.swift`, `WeekProgressTests.swift`

**Interfaces:**
- Produces:
  - `public struct RestTimer: Codable, Equatable, Sendable { setID: UUID; endsAt: Date; nextLabel: String; init(setID:startedAt:seconds:nextLabel:); func remaining(at: Date) -> TimeInterval /* ≥ 0 */; func adding(seconds: Int, now: Date) -> RestTimer /* endsAt never before now */; func isFinished(at: Date) -> Bool }`
  - `@MainActor public enum WorkoutSummary`: `volumeKg(_ workout: Workout) -> Double` (ticked `.normal` + `.drop`, weight × reps, nil weight counts 0); `setCounts(_ workout: Workout) -> (done: Int, total: Int)` (rows except `.left`, warm-ups included); `bestSetText(_ item: WorkoutExercise) -> String?` (heaviest ticked working set, ties by reps: `"72.5 × 8"`; cardio `"15 min · 5.5 km/h"`); `nextUpLabel(_ workout: Workout) -> String?` (first unticked working row by exercise `sortOrder` then `rowOrder`: `"Set 3 · Lat Pulldown"`); `nonisolated formatWeight(_ kg: Double) -> String` (`70`, `72.5`); `isComplete(_ item: WorkoutExercise) -> Bool` (has rows and all ticked).
  - `@MainActor public enum WeekProgress`: `completedPlanDayCount(_ workouts: [Workout], weekContaining: Date, calendar: Calendar = .current) -> Int` (distinct `planDay` ids among finished workouts with `startedAt` in the Monday week — use `CalendarWeek`); `daysWithWorkouts(_ workouts: [Workout], weekContaining: Date, calendar:) -> Set<Date>` (start-of-day of each finished workout, including ad hoc).
- [ ] **Step 1: Write failing tests:** RestTimer `remainingCountsDown`, `addingFifteen`, `minusFloorsAtNow`, `finished`, `codableRoundTrip`. Summary: `volumeIgnoresWarmupsAndUnticked`, `setCountsPairsAsOne`, `bestSetPicksHeaviestThenReps`, `nextUpLabelSkipsTicked`, `formatWeight`. Week: `distinctPlanDaysCounted` (Pull twice + Legs → 2), `adHocTicksDayButNotCount`, `sundayNightCountsInItsWeek` (Sun 23:30 in week of Mon 21 Dec 2026 with a fixed `TimeZone` calendar), `mondayStartsNewWeek`, `unfinishedIgnored`.
- [ ] **Step 2–4:** run (fail), implement, run (green).
- [ ] **Step 5: Commit** "Add rest timer, workout summary and week progress".

### Task 8: Active workout screen, Start / Resume

**Files:**
- Create in `App/Workout/`: `ActiveWorkoutView.swift` (`enum Mode { case live, edit }`), `WorkoutStatsHeader.swift`, `ExerciseBlockView.swift`, `SetRowView.swift` (strength + cardio variants), `FoldedExerciseRow.swift`, `ExercisePickerSheet.swift`, `ResumeBar.swift`, `AppState.swift`
- Modify: `App/RootView.swift`, `App/Plan/StartWorkoutBar.swift`, `App/Plan/DayDetailView.swift`, `App/Plan/PlanHomeView.swift`

**Interfaces:**
- Consumes: `WorkoutSession.*`, `WorkoutSummary.*`, `Prefill.previousText/values`, `WorkoutSession.setLabel`, `ExerciseImage`.
- Produces: `@Observable @MainActor final class AppState { var presentedWorkout: Workout?; let rest: RestController /* Task 9; stub with start/skip no-ops until then */ }` injected with `.environment`. `ActiveWorkoutView(workout: Workout, mode: Mode)`.

Behaviour (design doc "Active workout screen" is the source of truth):
- `RootView` presents `ActiveWorkoutView(mode: .live)` as a `fullScreenCover` when `appState.presentedWorkout` is set; on launch it does **not** auto-open. `ResumeBar` ("<title> · <elapsed> — Resume", lime) shows above the tab bar (`safeAreaInset(edge: .bottom)` on the `TabView` content) while `@Query` finds an unfinished workout and the cover is closed.
- `StartWorkoutBar(day:)`: enabled; "Start Workout" → `WorkoutSession.start`; if `.alreadyInProgress`, a `confirmationDialog`: "Resume <title>" / "Discard it and start <day>" (destructive). Shows "Resume" when the unfinished workout's `planDay` is this day. Plan home toolbar: "Empty workout" button → `startEmpty`.
- Header: chevron-down (closes cover), title, lime **Finish**; stats row (duration via `TimelineView(.periodic(from: startedAt, by: 1))`, volume, sets done/total).
- List: `ScrollViewReader` + `LazyVStack`. Order: complete exercises (`WorkoutSummary.isComplete`) render as `FoldedExerciseRow` ("<name> n/n ✓"; tap toggles a local `expanded` set) at the top, then the unfinished ones in `sortOrder`. After a tick completes an exercise, scroll to the first unfinished block. In `.edit` mode nothing folds.
- `ExerciseBlockView`: 32 pt `ExerciseImage`, name, "per side · rest after both" for unilateral, `Menu` ⋯ with Replace (opens picker in replace mode), Move up, Move down, Remove (`confirmationDialog` when any row is ticked). Table header `SET · PREVIOUS · KG · REPS · ✓` (cardio `SET · PREVIOUS · MIN · KM/H · INCL % · ✓`). "+ Add Set".
- `SetRowView`: set label is a `Menu` (Normal / Warm-up / Drop → `setType`); `TextField(value:format: .number)` with `.keyboardType(.decimalPad)` for kg/km/h/incline/min and `.numberPad` for reps; unticked values in `.secondary`, ticked row background `Theme.lime.opacity(0.14)`; ✓ button calls `tick`/`untick`, and on a non-nil rest result calls `appState.rest.start(seconds:setID:label:)` with `WorkoutSummary.nextUpLabel`; `.swipeActions` → Delete. Field edits save on submit / focus change. Keyboard toolbar "Next" moves focus kg → reps → next row's kg (`@FocusState` keyed by set id + field).
- `ExercisePickerSheet`: `@Query(sort: \Exercise.name)` + `.searchable`; rows with thumbnail and name; calls `addExercise` or `replaceExercise`.
- Finish: `confirmationDialog` "Finish workout? <n> unticked sets will be discarded." → `finish`, `rest.skip()`, close cover, switch to History tab and push that workout's detail. If `.nothingLogged`: alert "Nothing logged yet" with Discard (destructive) / Keep going.
- Every SwiftData error is logged (`Logger.workout`, new category) and shown in a simple alert; never swallowed.

- [ ] **Step 1:** Build the views with `#Preview`s using `PreviewPlan` plus a started Pull workout (add `PreviewPlan.startedWorkout()`).
- [ ] **Step 2: Build and run** on the simulator (XcodeBuildMCP `build_run_sim`); screenshot Pull started, one set ticked, an exercise folded.
- [ ] **Step 3: Manual check:** start Pull, tick all Lat Pulldown rows → it folds and the list scrolls to Single-Arm; L/R rows show `1 L`/`1 R`; mark a row warm-up → labels `W 1 2`; swipe-delete; replace via ⋯ then open the Pull day detail → plan unchanged; kill the app in the simulator (stop + relaunch) → Resume bar appears, ticks intact; Finish → detail shows.
- [ ] **Step 4: Commit** "Add the active workout screen with start and resume".

### Task 9: Rest bar and notifications

**Files:**
- Create: `App/Workout/RestController.swift`, `App/Workout/RestBar.swift`
- Modify: `App/Workout/ActiveWorkoutView.swift`, `App/Workout/AppState.swift`

**Interfaces:**
- Consumes: `RestTimer`.
- Produces: `@Observable @MainActor final class RestController { private(set) var timer: RestTimer?; func start(seconds: Int, setID: UUID, label: String); func adjust(by seconds: Int); func skip(); func restore() /* from UserDefaults key "restTimer", dropped if finished */ }`.

- [ ] **Step 1: Implement `RestController`.** `start` replaces any running timer, persists it (JSON in `UserDefaults`), asks notification permission the first time (`UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])`, skipped under `-uiTestInMemory`), schedules one `UNTimeIntervalNotificationTrigger` request with id `"rest"` ("Rest over" / "next: <label>", default sound). `adjust` reschedules; `skip` and finishing remove the pending request and clear storage. Check Context7 for current `UNUserNotificationCenter` async APIs.
- [ ] **Step 2: Implement `RestBar`:** `TimelineView(.periodic(from: .now, by: 0.5))` showing "Rest m:ss · <label>", −15s, +15s, Skip; when `isFinished`, `.sensoryFeedback(.success, trigger:)` and a short lime flash, then `skip()`. Shown with `safeAreaInset(edge: .bottom)` in `.live` mode only. `RootView` calls `rest.restore()` on launch.
- [ ] **Step 3: Simulator check:** tick Lat Pulldown set 1 → bar shows 2:30 counting; +15s → 2:45; tick 1 L on Single-Arm → no change… tick 1 R → restarts at 1:30; press Home (⇧⌘H) with 10 s left → the notification banner appears at zero; relaunch mid-rest → bar restored.
- [ ] **Step 4: Commit** "Add the phone rest countdown with notifications".

### Task 10: History tab

**Files:**
- Create in `App/History/`: `HistoryView.swift`, `HistoryList.swift` (inner view with `@Query` built from a limit), `HistoryCard.swift`, `WorkoutDetailView.swift`
- Modify: `App/RootView.swift` (replace History placeholder; tab selection in `AppState.selectedTab` so Finish can switch to it)

**Interfaces:**
- Consumes: `WorkoutSummary`, `ActiveWorkoutView(mode: .edit)`, `PlanSummary.formatRest`.
- Behaviour:
  - `HistoryView` holds `@State var limit = 20`; `HistoryList(limit:)` uses `FetchDescriptor<Workout>(predicate: finishedAt != nil, sortBy: startedAt desc)` with `fetchLimit = limit`; when the last card appears and `count == limit`, `limit += 20`. `ContentUnavailableView` when empty.
  - `HistoryCard`: title, date ("Mon 21 Dec"), duration, volume, "MoveMate" capsule when `source == .movemate`, then each exercise "<name> · <bestSetText>".
  - `WorkoutDetailView`: header (date, start time, duration, volume), each exercise and its rows read-only (label, weight × reps or cardio values); toolbar ⋯ → Edit (sheet with `ActiveWorkoutView(mode: .edit)`, which also shows a `DatePicker` for `startedAt` and a duration `Stepper` in 5-min steps; both save on change and keep `finishedAt = startedAt + duration`; "+ Add Set" passes `completedAt: workout.startedAt`; no ✓ untick, no rest bar; "Done" dismisses) and Delete (`confirmationDialog`, then `context.delete`, save, pop).
- [ ] **Step 1:** Implement with `#Preview`s (preview store with a finished workout).
- [ ] **Step 2: Simulator check:** Muse history shows 3 cards with the MoveMate tag; scroll; open one; edit a weight → back on the card the best set updates; change date; delete with confirm.
- [ ] **Step 3: Commit** "Add History with detail, edit and delete".

### Task 11: Plan-screen carry-overs

**Files:**
- Modify: `App/Plan/WeekStripView.swift`, `WeekDayView.swift`, `PlanHomeView.swift`, `ExerciseImage.swift`, `PlanDayCard.swift`, `ExerciseRow.swift`

- [ ] **Step 1: Week strip.** `PlanHomeView` passes `@Query(filter: finishedAt != nil)` workouts; `WeekStripView` uses `WeekProgress.completedPlanDayCount` (shown capped at `planDayCount`) and `daysWithWorkouts` for per-day ticks in `WeekDayView`. "Today" from `@State var now`, refreshed on `.onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged))` and when `scenePhase` becomes `.active`. Remove the "slice 2:" comment.
- [ ] **Step 2: Thumbnails.** `ExerciseImage(exercise:size: CGFloat = 52)`; decoded images cached in a `static let cache = NSCache<NSString, UIImage>()` keyed by slug (also cache misses with a sentinel so the bundle isn't re-searched).
- [ ] **Step 3: Card height** `.frame(minHeight: 250)` instead of fixed height; check the largest accessibility text size in the simulator (Settings → Accessibility → Display & Text Size → Larger Text) shows the whole card.
- [ ] **Step 4: Nil exercise tile.** `ExerciseRow` and `ExerciseBlockView` show a fallback tile (`questionmark` symbol, same size) when `exercise == nil`.
- [ ] **Step 5: Simulator check** after finishing a Pull workout: today ticked, "1 of 5 completed this week". Commit "Wire the week strip and fix slice 1 carry-overs".

### Task 12: UI test, docs, device install, merge

**Files:**
- Create: `UITests/LoggingUITests.swift`
- Modify: `UITests/PlanScreensUITests.swift` (launch with `-uiTestInMemory`), `docs/spec.md`, `README.md`

- [ ] **Step 1: UI test** `LoggingUITests.testLogFirstSetAndFinish`: launch with `-uiTestInMemory`; open Day 1; tap "Start Workout"; tap the first ✓ (give the tick button `accessibilityIdentifier("tick-0")` on the first row); assert a static text beginning "Rest" exists; tap "Finish", confirm; assert the History tab shows a "Pull" card. Run the `Workout` scheme tests with XcodeBuildMCP `test_sim` — all green; plus `swift test` green.
- [ ] **Step 2: Docs.** `docs/spec.md` §7: note that slice 2 was split (logging now; plan editor → "2b", before slice 3 or later as the user chooses) and that a phone rest countdown arrived early. Add a "Manual test — slice 2" section to `README.md` with the design doc's manual list; add a line on how history.json is bundled when present.
- [ ] **Step 3: Secrets check:** `git ls-files | grep -E 'history\.json|\.jpg$|Local\.xcconfig$'` prints nothing.
- [ ] **Step 4: Whole-branch review** (superpowers:requesting-code-review), fix findings.
- [ ] **Step 5: Device install — user steps** (the Mac must have `data/seed/history.json` and `Local.xcconfig` in place):
  1. Run `xcodegen` in the project folder (Claude does this).
  2. In Xcode: open `Workout.xcodeproj`; at the top bar pick scheme **Workout** and your **iPhone** as the destination (plug it in and unlock it).
  3. Press **⌘R**. If the phone says the developer isn't trusted: Settings → General → VPN & Device Management → your Apple ID → Trust.
  4. On the phone: the plan is still there, History shows 3 MoveMate sessions; start Pull, tick a set, lock the phone, and wait for the rest notification; finish.
- [ ] **Step 6: Merge** via superpowers:finishing-a-development-branch once the user confirms the phone check (merge `slice-2-logging` into `main`, push).
