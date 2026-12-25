# Slice 7b: Progress Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The Progress tab shows what got better, how often the user trains, each exercise's best over time, and body weight.

**Architecture:** WorkoutCore reads the store and returns plain `Sendable` values (`ProgressReader`); no screen holds a workout, set or exercise. The screens read again when they appear and after saves while visible. Swift Charts draws the charts.

**Tech Stack:** Swift 6, SwiftUI, SwiftData, Swift Charts, Swift Testing, XCTest (UI tests), xcodegen.

**Spec:** `docs/superpowers/specs/2026-12-26-slice-7b-progress-design.md`. Look: `.superpowers/brainstorm/35970-1798223702/content/progress-clean.html` (git-ignored mockup, approved).

## Global Constraints

- iOS 27.0 minimum. Apple frameworks only, $0, works offline. **No data-model change**: `BodyMetric` exists already.
- **Clean, and nothing that needs explaining:** no text, number or control on screen beyond what the spec lists. The Strength estimate is never shown, not even to VoiceOver.
- Weights in kg, printed with `WorkoutSummary.formatWeight`. Reps are integers.
- Colours from `Theme`; cards are `Theme.surface` with corner radius 16, like History. Touch targets at least 44 pt. Dynamic Type works.
- Counted sets: `completedAt != nil`, workout `finishedAt != nil`, `setType != .warmup`, reps > 0, exercise not cardio.
- Tests, previews and examples use made-up names and numbers (public repo).
- After adding a file under `App/` or `UITests/` run `xcodegen`; never edit the `.pbxproj`. Watch embedding stays off.
- **Don't boot a simulator.** Compile check: `set -o pipefail; xcodebuild build-for-testing -project Workout.xcodeproj -scheme Workout -destination 'generic/platform=iOS Simulator' | xcbeautify --quiet` (succeeds, no new warnings).
- Package tests: `cd Packages/WorkoutCore && swift test` (567 passing at the start). The "save failed … Code=513" lines are expected output of one test.
- Check Apple APIs with `DocumentationSearch` or Context7. Skills: swiftdata-pro, swift-testing-pro, swiftui-pro.
- Commit messages end with the session's attribution line.

## Review Focus

1. **A workout is deleted, edited, or its import undone while a Progress screen is open:** no crash; the numbers change. (Tasks 1–3)
2. **A SwiftData predicate that compiles but fails at run time on a stored file:** every fetch is also tested against an on-disk store. (Tasks 1, 2)
3. **An old workout is added or edited later than a newer one:** records follow start time, not the order of saving. (Task 1)
4. **Weeks across New Year and a clock change:** each bar is the right Monday-to-Sunday week. (Task 2)
5. **Decimal comma, empty or silly body weight:** "80,4" works where the comma is the decimal mark; empty or out-of-range text can't be saved and never crashes. (Task 4)

## File Structure

| File | Responsibility |
|---|---|
| `Packages/WorkoutCore/Sources/WorkoutCore/Progress/BestSet.swift` | The one best-set rule, used by History and Progress |
| `…/Progress/ExerciseProgress.swift` | One exercise over time: sessions, records, best |
| `…/Progress/ProgressOverview.swift` | What the tab shows |
| `…/Progress/ProgressReader.swift` | Reads the store and makes those values |
| `…/Progress/BodyWeightLog.swift` | Adding, correcting, deleting and checking body weights |
| `App/Progress/*.swift` | One view per file: the tab, its cards, the exercise list, one exercise, the chart, body weight and its form |

---

### Task 1: Best set and one exercise over time

**Files:** Create `Progress/BestSet.swift`, `Progress/ExerciseProgress.swift`, `Progress/ProgressReader.swift`; Modify `Display/WorkoutSummary.swift` (`bestSetText`), `App/History/HistoryFormat.swift` (`values`); Test `BestSetTests.swift`, `ExerciseProgressTests.swift`, `WorkoutSummaryTests.swift`

**Interfaces — produces:**

```swift
/// A set as Progress and History compare it. `weightKg` 0 means bodyweight.
public struct BestSet: Hashable, Sendable {
    public let weightKg: Double
    public let reps: Int
    public init?(weightKg: Double?, reps: Int?)      // nil when reps are missing or 0; nil weight becomes 0
    public func isBetter(than other: BestSet) -> Bool // heavier; at the same weight, more reps
    public var text: String                           // "55 kg × 11", "BW × 9"
    var strength: Double                              // weightKg * (1 + reps / 30)
}

public enum ProgressMeasure: Sendable { case weight, totalReps }

public struct ExerciseProgress: Hashable, Sendable {
    public struct Session: Identifiable, Hashable, Sendable {
        public let id: UUID            // the workout's id
        public let date: Date          // the workout's startedAt
        public let bestSet: BestSet
        public let totalReps: Int
        public let strength: Double    // the highest of that workout's sets; for drawing only
        public let isRecord: Bool
    }
    public let exerciseID: UUID
    public let name: String
    public let measure: ProgressMeasure
    public let sessions: [Session]     // oldest first
    public var best: Session?          // the first session that reached the best
    public var chartSessions: [Session] // the latest 30; in `.weight`, only those with weight
    public func resultText(_ session: Session) -> String // "55 kg × 11"; `.totalReps`: "24 reps", "1 rep"
}

@MainActor public enum ProgressReader {
    /// Nil when there is no such exercise (deleted) or it is cardio.
    public static func exercise(id: UUID, in context: ModelContext) throws -> ExerciseProgress?
}
```

Rules the types don't show:
- `measure` is `.weight` if any counted set of the exercise has weight, else `.totalReps`.
- `.weight`: a session is a record if its best set has weight and is better than that of every earlier session. `.totalReps`: if its total is higher than every earlier one. The first session is never a record. Sessions with the same start time: order by `id` so the result is stable.
- One session per workout, over all its slots of that exercise. Total reps adds every counted row, left and right included.
- Fetch only this exercise's completed sets (predicate on `exercise?.id` and `completedAt`); filter set type, reps and finished workouts in memory. Skip sets without a workout.
- `bestSetText` (strength part) picks the best through `BestSet`. It keeps its format ("72.5 × 8", "BW × 15"), returns nil when no set counts, and 0 kg reads "BW". `HistoryFormat.values` prints 0 kg as "BW" too, and still prints 0 reps as logged. Cardio is unchanged.

- [ ] **Step 1: Write the failing tests**
  - `BestSet`: 55×8 beats 52.5×12; 55×11 beats 55×10; equal isn't better; nil/0 reps give nil; nil and 0 kg are both "BW × 9"; `BestSet(weightKg: 60, reps: 10)?.strength == 80`.
  - `bestSetText`: `(100, 0 reps)` and `(80, nil)` rows lose to `(50, 10)`; only such rows gives nil; `(0, 12)` gives "BW × 12".
  - `ExerciseProgress`, through `ProgressReader.exercise` with `logWorkout`:
    - 50×10, 50×12, 50×12, 52.5×8 on four days: `isRecord == [false, true, false, true]`, `best` is the fourth; without the fourth, `best` is the second, not the third.
    - not counted: warm-up, unticked, 0 reps, an unfinished workout.
    - left 20×10 and right 22×10: best 22×10. A drop set counts.
    - no weight, `9,7,5` then `9,8,7`: `.totalReps`, totals 21 and 24, the second is a record, `resultText` "24 reps".
    - no weight first, then with weight: `.weight`; the first weighted session is a record; `chartSessions` leaves out the others; `sessions` keeps them.
    - the same exercise in two slots of one workout: one session.
    - saved out of order: records follow `startedAt`.
    - 31 sessions: `chartSessions.count == 30`, the oldest dropped.
    - after a set is edited, and after the best workout is deleted and saved: a new read gives the new best.
    - cardio and an unknown id give nil; no sets gives an empty `sessions` and nil `best`.
    - the same read works on a store file on disk (`WorkoutStore.makeContainer(url:)` in a temporary folder that the test removes).
- [ ] **Step 2: Run them:** `swift test --filter "BestSetTests|ExerciseProgressTests|WorkoutSummaryTests"`. Expected: they don't compile yet.
- [ ] **Step 3: Implement** the types and changes above.
- [ ] **Step 4: Run all package tests and the compile check.** Expected: all pass.
- [ ] **Step 5: Commit** "Slice 7b: best set rule and one exercise over time"

---

### Task 2: What the tab and the exercise list show

**Files:** Create `Progress/ProgressOverview.swift`; Modify `Progress/ProgressReader.swift`, `Display/WeekProgress.swift` if its week filter can be shared; Test `ProgressOverviewTests.swift`, `ProgressListTests.swift`

**Interfaces — consumes** Task 1's types. **Produces:**

```swift
public struct ProgressOverview: Hashable, Sendable {
    public struct NewRecord: Identifiable, Hashable, Sendable {
        public let id: UUID; public let name: String   // the exercise
        public let result: String                      // "55 kg × 11", "24 reps"
        public let gain: String                        // "+2.5 kg", "+2 reps"
    }
    public struct LastWorkout: Hashable, Sendable {
        public let title: String; public let date: Date
        public let exerciseCount: Int                  // exercises with a ticked set that isn't a warm-up, cardio included
        public let records: [NewRecord]                // in workout order
    }
    public struct Improvement: Identifiable, Hashable, Sendable {
        public let id: UUID; public let name: String; public let gain: String
    }
    public struct Week: Identifiable, Hashable, Sendable {
        public var id: Date { start }
        public let start: Date; public let workoutCount: Int  // start is a Monday
    }
    public let lastWorkout: LastWorkout?               // nil: no finished workout yet
    public let improvements: [Improvement]             // at most 3, biggest first
    public let weeks: [Week]                           // always 8, oldest first, the last is this week
    public let latestWeightKg: Double?
}

public struct ProgressDay: Identifiable, Hashable, Sendable {
    public enum ID: Hashable, Sendable { case planDay(UUID), other }
    public let id: ID; public let name: String         // the plan day's name; "Other"
}
public struct ProgressRow: Identifiable, Hashable, Sendable {
    public let id: UUID; public let name: String
    public let best: String?                           // nil: "Not done yet"
}

extension ProgressReader {
    public static func overview(now: Date, calendar: Calendar = .current, in context: ModelContext) throws -> ProgressOverview
    /// Plan order. "Other" is last, and only there if an exercise outside the plan has a counted set.
    public static func days(in context: ModelContext) throws -> [ProgressDay]
    /// The last finished workout's plan day if it still exists, else the first day.
    public static func suggestedDay(in context: ModelContext) throws -> ProgressDay.ID?
    /// Plan order ("Other": by name). Cardio left out; an exercise twice in a day is listed once.
    public static func rows(for day: ProgressDay.ID, in context: ModelContext) throws -> [ProgressRow]
}
```

Rules:
- **Gain** compares a best with the best before it: kg if the weight differs, else reps; `.totalReps`: the totals. Format: `+` and `formatWeight` + " kg", or " reps" / " rep".
- **Last workout:** the finished workout with the latest `startedAt` not after `now`. A record means this workout's session has `isRecord`.
- **Improvements:** sessions from (now − 30 days, now] against those from (now − 60, now − 30], by start time. `measure` comes from these 60 days only, so no older history is read. Only exercises that got better, sorted by relative gain in the highest strength (`.totalReps`: in totals), ties by name.
- **Weeks** use `CalendarWeek`. Every finished workout counts, also one with only cardio.
- Read only what is needed: never fetch all workouts or all sets. For "Other", ask for one counted set per exercise outside the plan.

- [ ] **Step 1: Write the failing tests** (fixed `now` and a fixed Gregorian calendar with time zone Asia/Kolkata)
  - empty store: `lastWorkout` nil, 8 weeks of 0, no improvements, no weight, `days` empty, `suggestedDay` nil.
  - one workout: 0 records, `exerciseCount` right with a warm-up-only and a cardio exercise in it.
  - weight up: "+2.5 kg"; same weight: "+2 reps", "+1 rep"; heavier with fewer reps: "+2.5 kg"; total reps: "+3 reps".
  - improvements: only in one window: none; worse: none; four improved: the three biggest in order; day 30 and 31 land in the right window; a set older than 60 days changes nothing.
  - weeks: Sunday 23:59 and Monday 00:00 fall in different weeks; a run across 1 January; time zone Europe/London across the end of October; an unfinished workout doesn't count.
  - `days` / `rows`: plan order, no cardio, "Not done yet" is nil, "Other" only when needed and gone when its only workout is deleted, a deleted plan day falls back to the first.
  - after an import is undone (`ImportUndo`), a new overview no longer has its workouts.
  - all four functions on a store file on disk.
- [ ] **Step 2: Run them:** `swift test --filter "ProgressOverviewTests|ProgressListTests"`. Expected: they don't compile yet.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run all package tests.** Expected: all pass.
- [ ] **Step 5: Commit** "Slice 7b: numbers for the Progress tab"

---

### Task 3: The Progress screens

**Files:** Create in `App/Progress/`: `ProgressHomeView.swift`, `LastWorkoutCard.swift`, `ImprovementsCard.swift`, `WeeksChart.swift`, `ProgressExercisesView.swift`, `ExerciseProgressView.swift`, `ExerciseProgressChart.swift`, `ProgressRefresh.swift`; Modify `App/RootView.swift`, `App/Workout/AppState.swift` only if navigation needs it; Delete `App/PlaceholderTab.swift`

**Interfaces — consumes** Tasks 1 and 2. **Produces:** `enum ProgressRoute: Hashable { case exercises, exercise(UUID), bodyWeight }`, the `navigationDestination` values in `ProgressHomeView`'s `NavigationStack`. Until Task 4 the tab has no Body weight row. `View.refreshingProgress(_ read: @escaping () -> Void)`, used by every Progress screen.

What each screen shows is in the spec and the mockup. Points they leave open:
- **Refreshing** (`ProgressRefresh`): read on appear, on return to the foreground, at a day change, and after `ModelContext.didSave` of the main context. Not while off screen or while `appState.presentedWorkout` is set; read once when that becomes nil. Reads caused by saves run after the save has finished, joined into one.
- **A failed read** is logged and shows `ContentUnavailableView("Couldn't Load Progress", …)`, never the empty state. Earlier values stay if there are any.
- **Nothing yet:** "Finish a workout and your progress shows up here."
- **Last workout:** `Theme.cardGradient(sortOrder: 1)`. "1 new record" / "2 new records"; "No new records" with "9 exercises done" ("1 exercise done"). 3 rows, then "Show all".
- **Weeks:** number above each bar except 0; labels only under the first bar and "This week". VoiceOver reads each week: "Week of 7 December, 4 workouts".
- **Exercise chart:** 2 pt line, points, real dates on x. `Strength` has no y axis; the others have at most 4 whole-number-friendly ticks. The buttons sit below, the chosen one lime with black text. Captions: "Goes up when you lift more or do more reps." / "Your heaviest set each time, in kg." / "All your reps in one workout." / "The most reps in one set."
- **Selecting a point** (`chartXSelection`, nearest session) shows its date and the real set or reps in place of the caption. VoiceOver reads each point as date and result, never the estimate.
- One charted session (or none): no chart and no buttons. One session: "First time" instead of "Your best".
- An exercise that no longer exists: `ContentUnavailableView("Exercise Removed", systemImage: "trash")`.
- `.resumeBarInset()` on the tab's root, as on the other tabs.
- `#Preview` for the tab (empty, first weeks, months), the exercise list, and an exercise with weight, without weight, and done once. Build preview values directly; no store needed for the cards.

- [ ] **Step 1: Check the Swift Charts selection, axis and accessibility APIs** in Apple's docs.
- [ ] **Step 2: Build the screens**, then `xcodegen`.
- [ ] **Step 3: Compile check and package tests.** Expected: succeed, no new warnings.
- [ ] **Step 4: Commit** "Slice 7b: Progress screens"

---

### Task 4: Body weight, UI test and docs

**Files:** Create `Progress/BodyWeightLog.swift`, `BodyWeightLogTests.swift`, `App/Progress/BodyWeightView.swift`, `App/Progress/BodyWeightForm.swift`, `UITests/ProgressUITests.swift`; Modify `ProgressHomeView.swift` (the Body weight row), `README.md`, `docs/spec.md` §7, `docs/slices/slice-7-handoff.md`

**Interfaces — produces:**

```swift
public struct BodyWeightEntry: Identifiable, Hashable, Sendable {
    public let id: UUID; public let date: Date; public let weightKg: Double; public let waistCm: Double?
}
@MainActor public enum BodyWeightLog {
    public static let weightRange = 20.0...300.0
    public static let waistRange = 30.0...200.0
    public static func entries(in context: ModelContext) throws -> [BodyWeightEntry]  // newest first
    /// Adds an entry, or changes the one with `id`. Throws, and saves nothing, when a value is out of range or the date is after `now`.
    public static func save(id: UUID?, date: Date, weightKg: Double, waistCm: Double?, now: Date, in context: ModelContext) throws
    public static func delete(id: UUID, in context: ModelContext) throws   // nothing happens if it is gone
    /// Locale-aware. Nil when the text isn't a number.
    public nonisolated static func number(from text: String, locale: Locale = .current) -> Double?
}
```

- A failed save rolls back and is shown through `appState.report`.
- The row on the tab: "Body weight" with "80.4 kg", or "Add". It is there with no workouts too. It opens the body weight screen.
- The screen: latest, chart from two entries on (same style as the exercise chart, y range fitted to the data), list. "+" in the toolbar. With no entries: `ContentUnavailableView` with an "Add" button.
- The form: Cancel, Save (disabled while anything is invalid), Date (`in: ...now`), Weight (starts at the latest weight; empty the first time), "Waist (optional)". No error texts beyond a short range hint under a wrong value.

- [ ] **Step 1: Write failing tests:** add, change, delete; newest first, also with two on one day; 19.9, 300.1, waist 29 and a future date throw and save nothing; `number(from: "80,4", locale: de_DE)` and `("80.4", en_US)` are 80.4; `""`, `"abc"` and `"-5"` can't be saved; a store file on disk.
- [ ] **Step 2: Run them** (they don't compile), **implement, run all package tests.**
- [ ] **Step 3: Build the row, screen and form;** `xcodegen`; compile check.
- [ ] **Step 4: UI test** `ProgressUITests` (launch as in `LoggingUITests`): Progress says "Finish a workout…"; log one set of Lat Pulldown 70 × 10 and finish; Progress shows "No new records"; All exercises → Lat Pulldown shows "First time" and "70 kg × 10". Second test: add body weight 80.4, see it on the tab, change it to 80, delete it, the row says "Add". Compile only; the controller runs it once a simulator time is agreed.
- [ ] **Step 5: Docs.** README: a "Progress" section with "Manual test — slice 7, Progress" checkboxes (installing keeps the data; the numbers match History; edit and delete a workout; pull-ups in total reps; body weight add, correct, delete; airplane mode; VoiceOver; large text; the tab opens without a pause). Spec §7: "Slice 7b as built". Hand-off: Part B section in the style of Part A.
- [ ] **Step 6: Commit** "Slice 7b: body weight, UI test and docs"
