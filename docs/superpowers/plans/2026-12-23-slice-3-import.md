# Slice 3 — Muse Import Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Import Muse plan and history JSON by paste or file, with a preview of every change, confirm-to-apply, clear field-and-line errors, and Undo for the last history import.

**Architecture:** All rules live in `Packages/WorkoutCore` as `@MainActor` functions, unit-tested with `swift test`: text clean-up and line location, file detection, plan preview/apply, history preview/apply, undo record. Preview only reads the store; apply re-derives from the file and saves once. The existing `PlanImporter` / `HistoryImporter` are extended (the seed and first-launch load call the same apply code). The app adds a thin Import sheet, an "Open in" handler and a pending-file banner. No schema change (stays V2).

**Tech Stack:** Swift 6 mode, SwiftUI (`PasteButton`, `.fileImporter`, `.onOpenURL`), SwiftData, Foundation `JSONDecoder`, Swift Testing, XCTest UI tests, xcodegen.

**Spec:** `docs/superpowers/specs/2026-12-23-slice-3-import-design.md` (read it; this plan argues from it). Product spec: `docs/spec.md` §3, §5, §8. Conventions: `docs/superpowers/specs/2026-12-22-slice-2-logging-design.md`.

## Global Constraints

- iOS `27.0`; schema stays **V2** — no model property added or changed.
- No third-party dependencies, no network, works in airplane mode.
- Public repo: never commit `data/seed/history.json`, `data/exercise-images/*.jpg`, `Local.xcconfig`; test fixtures use invented numbers.
- Edit `project.yml`, never `.pbxproj`; run `xcodegen` after each change to it.
- Names matched with `NameKey` (case-insensitive, trimmed); stored names trimmed.
- A plan import never changes a `Workout`, `WorkoutExercise` or `WorkoutSet` except clearing `Workout.planDay` for a removed day.
- Nothing is saved before the user taps Import; a failing import leaves the store unchanged.
- Error text format: `Line N, <field>: <reason>` (field only when no line is found).
- Use project skills: swiftdata-pro (Tasks 3–6), swift-testing-pro (all tests), swiftui-pro (Tasks 7–9). Context7 for `PasteButton`, `.fileImporter`, security-scoped URLs, `CFBundleDocumentTypes`.
- WorkoutCore tests: `cd Packages/WorkoutCore && swift test 2>&1 | xcbeautify`. Simulator: XcodeBuildMCP (`session_show_defaults` first), scheme `Workout`.
- Any Xcode clicking the user must do is written out step by step.
- Commit messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. **A paste straight out of Muse chat** (sentence + ```` ```json ```` fence + sentence) must import, with error lines matching the pasted text. Test: `ImportTextTests.fencedPasteWithChatText` (Task 1).
2. **A one-day plan file with the switch off** must leave the other four days and every workout link untouched. Test: `PlanApplyTests.oneDayFileKeepsOtherDays` (Task 4).
3. **Removing the day of an in-progress workout** keeps the workout, its sets and its title; only the link clears. Test: `PlanApplyTests.removingDayKeepsUnfinishedWorkout` (Task 4).
4. **Undo after logging a new workout in the app** removes only the imported ones. Test: `ImportUndoTests.undoKeepsAppLoggedWorkouts` (Task 6).
5. **Clipboard holding non-JSON text** (a URL, a chat sentence) gives "This doesn't look like a Muse file" and saves nothing. Test: `ImportFileTests.plainTextIsRejected` (Task 2).

---

### Task 1: Paste clean-up, line locator, `ImportError`

**Files:**
- Create: `Packages/WorkoutCore/Sources/WorkoutCore/Import/ImportText.swift`, `.../Import/JSONLineLocator.swift`, `.../Import/ImportError.swift`
- Test: `Packages/WorkoutCore/Tests/WorkoutCoreTests/ImportTextTests.swift`, `.../JSONLineLocatorTests.swift`

**Interfaces:**
- Produces:
  - `public struct ImportError: Error, Equatable, CustomStringConvertible { public let field: String?; public let line: Int?; public let reason: String }` — `description` = `"Line \(line), \(field): \(reason)"`, dropping the parts that are nil.
  - `public enum ImportText { public static func extractJSON(from text: String) -> (json: String, lineOffset: Int)? }` — fenced block contents if a fence exists, else first `{` … last `}`; `lineOffset` = number of lines before the extracted part; nil when there is no `{`.
  - `enum JSONLineLocator { static func line(ofField field: String, in json: String) -> Int?; static func line(atOffset utf8Offset: Int, in json: String) -> Int }` — `field` uses `PlanImportError.path` syntax (`planDays[0].exercises[2].targetSets`, `(root)` → 1). 1-based lines.

- [ ] **Step 1: Write failing tests**
  - `fencedPasteWithChatText`: input `"Here's your plan:\n```json\n{\"version\":1}\n```\nEnjoy!"` → json `{"version":1}`, lineOffset `2`.
  - `bareJSON`: `{"a":1}` → same text, offset 0. `chatAroundBraces`: `"Sure!\n{\"a\":1}\nThanks"` → `{"a":1}`, offset 1. `noBraceIsNil`: `"https://example.com"` → nil.
  - Locator on a 10-line plan fixture string: `planDays[0].exercises[1].targetSets` → the line holding that key; `planDays[1]` → line of the second day's `{`; `exercises[0].name` with `"name"` also appearing inside a string value earlier → still the right line (scanner skips strings); unknown path → nil; `line(atOffset:)` of the first char of line 3 → 3.
  - `ImportError` descriptions: all three combinations.
- [ ] **Step 2:** Run `swift test --filter "ImportTextTests|JSONLineLocatorTests"` — FAIL (types missing).
- [ ] **Step 3: Implement.** Locator: single pass over UTF-8 tracking line number, in-string/escape state, and a stack of containers (object: current key; array: current index). Match when the stack's path equals the target path; return the line of the key (object member) or of the element's first character (array element).
- [ ] **Step 4:** Run the same filter — PASS.
- [ ] **Step 5:** Commit `Add paste clean-up, JSON line locator and ImportError`.

### Task 2: `ImportFile` — detect, version check, decode with lines

**Files:**
- Create: `Packages/WorkoutCore/Sources/WorkoutCore/Import/ImportFile.swift`
- Modify: `.../Import/PlanFile.swift`, `.../Import/HistoryFile.swift` (keep `decode(from:)`; it still throws `PlanImportError` for the seed path)
- Test: `.../ImportFileTests.swift`; update `HistoryImporterTests.malformedFileNamesTheField` and `PlanFileTests` to assert the field (carry-over).

**Interfaces:**
- Consumes: Task 1.
- Produces: `public enum ImportFile: Sendable { case plan(PlanFile), history(HistoryFile) }` with `public static func read(text: String) throws(ImportError) -> ImportFile` and `public static func read(data: Data) throws(ImportError) -> ImportFile` (UTF-8 decode → `read(text:)`; non-UTF-8 → reason "The file isn't text").

- [ ] **Step 1: Write failing tests**
  - `detectsPlan` (top-level `planDays`), `detectsHistory` (`workouts`), `bothKeysRejected`, `neitherRejected` → reason `"This doesn't look like a Muse file"`, `plainTextIsRejected` (`"see you at the gym"`) → same reason, `field == nil`.
  - `versionTwoRejected` → reason `"This file uses format version 2; this app reads version 1."`.
  - `typeMismatchHasFieldAndLine`: plan with `"targetSets": "three"` on pasted line 9 (inside a fence with 2 lines of chat above) → `field == "planDays[0].exercises[0].targetSets"`, `line == 9`.
  - `missingKeyHasLine`, `syntaxErrorHasLine` (trailing comma on line 4 → `line == 4`), `unknownExerciseHasLine` (see Task 4: `read` itself only decodes; unknown exercise is checked in preview, which also returns `ImportError` with the line of `planDays[d].exercises[i].exercise`).
  - Update the two existing malformed tests to check `field`.
- [ ] **Step 2:** Run `swift test --filter "ImportFileTests|PlanFileTests|HistoryImporterTests"` — new tests FAIL.
- [ ] **Step 3: Implement.** Detect by reading the top-level keys with `JSONSerialization` (a non-object or invalid text → the "doesn't look like a Muse file" reason only when there is no `{`; otherwise the syntax error with its line). Convert `PlanImportError.invalidFile` → `ImportError` with `JSONLineLocator.line(ofField:)` + `lineOffset`. For syntax errors, take the line from the decoder's message (swift-foundation says "around line N") or `NSJSONSerializationErrorIndex` → `line(atOffset:)`; verify which one this Foundation gives with a quick test before choosing.
- [ ] **Step 4:** Run the filter — PASS.
- [ ] **Step 5:** Commit `Detect plan vs history files and report field and line`.

### Task 3: Plan preview

**Files:**
- Create: `Packages/WorkoutCore/Sources/WorkoutCore/Import/PlanImportPreview.swift`
- Modify: `.../Import/PlanImporter.swift`
- Test: `.../PlanPreviewTests.swift`

**Interfaces:**
- Consumes: `PlanFile`, `ImportError`, `NameKey`.
- Produces:
  ```swift
  public struct PlanImportPreview: Equatable, Sendable {
      public struct Day: Equatable, Sendable { public var name: String; public var lines: [String] }
      public struct MissingDay: Equatable, Sendable { public var name: String; public var linkedWorkouts: Int }
      public var addedDays: [Day]
      public var changedDays: [Day]
      public var unchangedDays: [String]
      public var missingDays: [MissingDay]
      public var libraryLines: [String]       // "New: Cable Fly", "Lat Pulldown: rest 150→120 s"
      public var skipped: [String]            // "Second 'Pull' in the file"
      public var renameHint: String?          // "Looks like a rename? Turn on 'Also remove' to replace Pull with Pull A"
      public var dayOrder: [String]?          // nil when the order doesn't change
      public func hasChanges(removingMissing: Bool) -> Bool
  }
  extension PlanImporter {
      public static func preview(_ file: PlanFile, json: String, lineOffset: Int, context: ModelContext) throws(ImportError) -> PlanImportPreview
  }
  ```
  (`json`/`lineOffset` only to give the unknown-exercise error its line; builder may bundle them in a small `ImportSource` struct returned by `ImportFile` instead.)
- Exercise line copy: `"+ Cable Fly 3×10–12"`, `"− Pec Deck"`, `"Lat Pulldown: 3→4 sets, rest 150→120 s"`, `"Order changed"`; cardio items with nil reps: `"+ Treadmill Walk 1 set"`.

- [ ] **Step 1: Write failing tests** (store seeded from `seedPlanData()` unless noted):
  - `sameFileHasNoChanges`: preview of the seed file → all 5 in `unchangedDays`, `hasChanges(removingMissing: true) == false`.
  - `changedDayLines`: Pull with Lat Pulldown 4 sets + rest 120, one exercise removed, one added → exact `lines`.
  - `addedDay`, `missingDaysCountLinks` (2 finished workouts linked to Legs → `linkedWorkouts == 2`), `oneDayFile` (only Pull → 4 `missingDays`, Pull unchanged → `hasChanges(removingMissing: false) == false`).
  - `libraryUpdates` (muscles/cues/rest change, new exercise), `duplicateDayInFileSkipped`, `renameHint` (Pull missing, "Pull A" added), `dayOrderWhenTie` (new day `sortOrder` 2 → `dayOrder` lists ties by name).
  - `dayExerciseFromLibraryAccepted` (file `exercises: []`, day uses "Lat Pulldown") and `unknownExerciseError` (name in neither → `ImportError` field `planDays[0].exercises[0].exercise`, reason mentions the name, line set).
  - `previewSavesNothing`: `context.hasChanges == false` after preview.
- [ ] **Step 2:** `swift test --filter PlanPreviewTests` — FAIL.
- [ ] **Step 3: Implement** `preview` in `PlanImporter.swift` (read-only fetches; no inserts).
- [ ] **Step 4:** PASS.
- [ ] **Step 5:** Commit `Preview plan imports`.

### Task 4: Plan apply (and seed through it)

**Files:**
- Modify: `.../Import/PlanImporter.swift`; `App/Plan/PlanHomeView.swift` (`@Query(sort: [SortDescriptor(\PlanDay.sortOrder), SortDescriptor(\PlanDay.name)])`); views that read a `PlanDay` (`DayDetailView`, `PlanDayCard`, `StartWorkoutBar`, `DayDetailHeader`) guard with `isAlive`.
- Test: `.../PlanApplyTests.swift`; existing `PlanImporterTests` must stay green.

**Interfaces:**
- Produces: `public static func apply(_ file: PlanFile, removingMissingDays: Bool, context: ModelContext) throws -> String` (returns the confirmation text, e.g. `"Plan updated: 1 day changed, 2 exercises added"`). `seedIfEmpty` keeps its signature and calls `apply(file, removingMissingDays: false, …)` after its empty check.

- [ ] **Step 1: Write failing tests:**
  - `changedDayReplaced` (targets, order, notes, `sortOrder` match the file; old `PlanExercise` rows gone).
  - `oneDayFileKeepsOtherDays` (other 4 days and their exercises identical; every workout's `planDay` unchanged).
  - `removeMissingClearsLinks` (switch on: Legs deleted, its 2 finished workouts have `planDay == nil`, same title and set count).
  - `removingDayKeepsUnfinishedWorkout` (unfinished workout of Legs: still unfinished, sets intact, `planDay == nil`).
  - `exercisesNeverDeleted` (file without "Hip Thrust" → `Exercise` still exists), `demoVideoNameKept`.
  - `namesTrimmed` (`"  Pull  "` stored as `"Pull"`), `applyTwiceSameStore` (second preview `hasChanges == false`, counts equal).
  - `badFileChangesNothing` (unknown exercise → throws; all counts and a sample target equal before/after).
- [ ] **Step 2:** `swift test --filter "PlanApplyTests|PlanImporterTests"` — new tests FAIL.
- [ ] **Step 3: Implement** `apply`: validate fully (reuse preview's validation) → upsert exercises → for each file day upsert + replace rows → if removing, clear links then delete → one `save()`. On any thrown error before save, `context.rollback()`.
- [ ] **Step 4:** PASS; build the app on the simulator (sort change compiles).
- [ ] **Step 5:** Commit `Apply plan imports; days sort by order then name`.

### Task 5: History preview and apply

**Files:**
- Create: `.../Import/HistoryImportPreview.swift`
- Modify: `.../Import/HistoryImporter.swift`, `.../Import/NameKey.swift`
- Test: `.../HistoryImporterTests.swift` (extend)

**Interfaces:**
- Produces:
  ```swift
  public struct HistoryImportPreview: Equatable, Sendable {
      public struct Row: Equatable, Sendable { public var date: String; public var title: String; public var setCount: Int; public var source: String }
      public var willAdd: [Row]
      public var alreadyImported: [Row]
      public var skipped: [String]        // "Pull on 2026-03-02 appears twice in this file"
      public var newExercises: [String]
      public var sameDayNotes: [String]   // "You also logged Pull on 2 Mar in the app"
      public var hasChanges: Bool { !willAdd.isEmpty }
  }
  public struct ImportReceipt: Equatable, Sendable { public var workoutIDs: [UUID]; public var createdExerciseIDs: [UUID]; public var summary: String }
  extension HistoryImporter {
      public static func preview(_ file: HistoryFile, context: ModelContext, calendar: Calendar = .current) throws(ImportError) -> HistoryImportPreview
      public static func apply(_ file: HistoryFile, context: ModelContext, calendar: Calendar = .current) throws -> ImportReceipt
  }
  ```
  `importHistory(context:data:calendar:)` stays and calls `apply`, returning `workoutIDs.count`. `NameKey.looseTitle(_:)`: lowercased, trimmed, inner whitespace collapsed, `–`/`—` → `-`.
- [ ] **Step 1: Write failing tests:** `previewListsAddAndAlready`, `looseTitleDuplicate` (`"Day 4 - Shoulders + arms"` vs stored `"Day 4 – Shoulders + Arms"` same date → already imported), `inFileDuplicateListed` (no silent skip), `newExercisesListed`, `sameDayNoteForAppWorkout` (app workout at 18:00 on that date, different title → note, still added), `receiptHasIDs`, `secondApplyAddsNothing`, `previewSavesNothing`.
- [ ] **Step 2:** `swift test --filter HistoryImporterTests` — new tests FAIL.
- [ ] **Step 3: Implement**; preview and apply share one matching pass.
- [ ] **Step 4:** PASS.
- [ ] **Step 5:** Commit `Preview history imports and return a receipt`.

### Task 6: Undo record, and history waits for the plan seed

**Files:**
- Create: `.../Import/ImportUndo.swift`
- Modify: `.../Import/LaunchSetup.swift`
- Test: `.../ImportUndoTests.swift`, `.../LaunchSetupTests.swift` (extend)

**Interfaces:**
- Produces:
  ```swift
  public struct ImportUndoRecord: Codable, Equatable, Sendable { public var date: Date; public var workoutIDs: [UUID]; public var createdExerciseIDs: [UUID]; public var summary: String }
  @MainActor public enum ImportUndo {
      public static let key = "lastHistoryImport"
      public static func record(_ receipt: ImportReceipt, at date: Date, defaults: UserDefaults)
      public static func load(defaults: UserDefaults) -> ImportUndoRecord?
      /// Deletes the listed workouts that still exist and the listed exercises nothing uses; saves; clears the record. Returns workouts removed.
      public static func undo(context: ModelContext, defaults: UserDefaults) throws -> Int
  }
  ```
- [ ] **Step 1: Write failing tests:** `recordRoundTrips`, `undoRemovesOnlyListed`, `undoKeepsAppLoggedWorkouts`, `undoRemovesUnusedCreatedExercise`, `undoKeepsCreatedExerciseStillUsed` (now in a plan day or an app workout), `undoSkipsAlreadyDeleted`, `undoClearsRecord`; `LaunchSetupTests.historyWaitsForPlanSeed` (`planSeeded` false → no workouts, `historyLoaded` unset), and `firstLaunchLoadMakesNoUndoRecord`.
- [ ] **Step 2:** `swift test --filter "ImportUndoTests|LaunchSetupTests"` — FAIL.
- [ ] **Step 3: Implement**; "unused" = no `WorkoutSet`, `WorkoutExercise` or `PlanExercise` whose `exercise?.id` equals it (in-memory scan is fine at this size).
- [ ] **Step 4:** Full `swift test` — PASS.
- [ ] **Step 5:** Commit `Undo the last history import; load history only after the plan seed`.

### Task 7: Import sheet (paste, file, preview, error, undo)

**Files:**
- Create: `App/Import/ImportSheet.swift` (state machine + layout), `App/Import/PlanPreviewList.swift`, `App/Import/HistoryPreviewList.swift`, `App/Import/ImportModel.swift`
- Modify: `App/Plan/PlanHomeView.swift` (toolbar button "Import from Muse", `systemImage: "square.and.arrow.down"`), `App/Workout/AppState.swift`

**Interfaces:**
- Consumes: `ImportFile`, `PlanImporter.preview/apply`, `HistoryImporter.preview/apply`, `ImportUndo`.
- Produces: `AppState.importRequest: ImportRequest?` where `struct ImportRequest: Identifiable { let id = UUID(); var data: Data? }` (nil data = empty state). `ImportModel` (`@Observable @MainActor`): `enum Phase { case empty, plan(PlanFile, PlanImportPreview), history(HistoryFile, HistoryImportPreview), failed(ImportError) }`, `var removeMissing = false`, `func load(text:)`, `func load(data:)`, `func confirm(context:defaults:) throws -> String`.

- [ ] **Step 1:** Build the views per the design's **Screens** section (`PasteButton(payloadType: String.self)`, `.fileImporter(allowedContentTypes: [.json])` reading via security-scoped access, `List` sections, lime Import disabled when `!hasChanges`, Undo row with confirm dialog copy from the design). Confirmation after Import: dismiss sheet and set `appState` toast/alert text. Errors from apply go through `appState.report`.
- [ ] **Step 2:** Add `#Preview`s for plan preview, history preview and error states using `PreviewPlan.container`.
- [ ] **Step 3:** `build_run_sim`; open Import, paste the seed plan (copy `data/seed/plan.json` into the simulator pasteboard with `xcrun simctl pbcopy booted < data/seed/plan.json`) → "Nothing to change"; screenshot.
- [ ] **Step 4:** Commit `Add the Import sheet`.

### Task 8: Open in Workout, pending-file banner, Plan path in AppState

**Files:**
- Modify: `project.yml` (target `Workout` → `info:` with `CFBundleDocumentTypes` for `public.json`, `LSHandlerRank` `Alternate`, `LSSupportsOpeningDocumentsInPlace` `YES`; confirm keys with Context7), `App/RootView.swift` (`.onOpenURL`), `App/Workout/AppState.swift` (`planPath: [PlanDay]`, `pendingImportData: Data?`), `App/Plan/PlanHomeView.swift` (`NavigationStack(path:)`)
- Create: `App/Import/PendingImportBanner.swift`

**Interfaces:**
- Produces: `AppState.openImport(_ data: Data)` — if `presentedWorkout != nil || editingWorkout != nil`, store `pendingImportData` (replacing any older one); otherwise `selectedTab = .plan`, `planPath = []`, `importRequest = ImportRequest(data:)`. Cover/edit `onDismiss` calls `openPendingImportIfAny()`.

- [ ] **Step 1:** Edit `project.yml`, run `xcodegen`, build. Check the built Info.plist contains `CFBundleDocumentTypes`.
- [ ] **Step 2:** Wire `onOpenURL` (start/stop security-scoped access; read `Data`; pass to `openImport`). Banner copy: "Muse file ready to import — finish or close the workout to review it".
- [ ] **Step 3:** Simulator: drag a `.json` into Files, open it → share sheet → Workout → Import sheet appears. With a workout open → banner, sheet after closing. Screenshot both.
- [ ] **Step 4:** Commit `Open Muse JSON files from Files and the share sheet`.

### Task 9: UI test, manual test note, device run

**Files:**
- Create: `UITests/ImportUITests.swift`
- Modify: `README.md` (short "Importing from Muse" section), `docs/spec.md` §7 slice 3 "as built" line

- [ ] **Step 1:** `testPasteOneDayPlan`: launch `-uiTestInMemory`; put a one-day Pull JSON (Lat Pulldown 4 sets) on `UIPasteboard.general`; Plan home → "Import from Muse" → Paste (accept the system paste prompt if it appears in tests) → preview shows "Lat Pulldown: 3→4 sets" and "Not in this file" → Import → open Day 1 → row shows 4 sets. If `PasteButton` can't be driven, add a DEBUG-only `-uiTestImportJSON <base64>` launch argument feeding `openImport` (builder's call, per design).
- [ ] **Step 2:** Run `test_sim` — all UI tests PASS; `swift test` PASS.
- [ ] **Step 3:** Write the manual test note (design § Testing → Manual) into the PR description; run it on the simulator.
- [ ] **Step 4:** Install on the iPhone 13 (README steps; Team ID stays in `Local.xcconfig`). Check plan + history intact; paste a real Muse reply; Undo a history import. Write down results.
- [ ] **Step 5:** `git ls-files | grep -E "history.json|exercise-images/.*\.jpg|Local.xcconfig$"` → empty. Commit `Import UI test and docs`.
- [ ] **Step 6:** Whole-branch review (superpowers:requesting-code-review), fix, then superpowers:finishing-a-development-branch to merge to `main`.
