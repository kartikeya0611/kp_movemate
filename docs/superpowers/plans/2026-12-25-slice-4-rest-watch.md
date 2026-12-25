# Slice 4 — Rest Timer on the Watch Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Tick sets from the iPhone or the Apple Watch, see the rest count down on both, and be alerted once, on the right device, even when the Watch has been out of the phone's reach.

**Architecture:** The phone's SwiftData store is the master copy. The phone sends the Watch a `WorkoutSnapshot` (whole workout + rest); the Watch sends back `WatchCommand`s and shows "snapshot + unsent commands". All rules live in `Packages/WorkoutCore/Sources/WorkoutCore/Watch/` and are tested with `swift test`; the two apps only add thin `WCSession`, notification and SwiftUI layers.

**Tech Stack:** Swift 6 mode, SwiftUI, SwiftData, WatchConnectivity, UserNotifications, Swift Testing, XCTest UI tests, xcodegen.

**Spec:** `docs/superpowers/specs/2026-12-25-slice-4-rest-watch-design.md` (read it; this plan argues from it). Background: `docs/slices/slice-4-brief.md`.

## Global Constraints

- iOS `27.0`, watchOS `27.0`. SwiftData schema stays **V2**: no model property added or changed.
- Apple frameworks only. No HealthKit, no background session, no network.
- Watch embedding stays **off** in committed `project.yml`. Edit `project.yml`, never `.pbxproj`; run `xcodegen` after each change.
- Alert rule: the device you tick on owns the rest's alert. A set ticked on the Watch always buzzes the wrist.
- Never set `isIdleTimerDisabled`: the phone auto-locks as usual.
- Rest buttons are −15 / Skip / +15. Crown steps: 0.5 kg, 1 rep, 5 s of rest; cardio 1 min, 0.1 km/h, 0.5 %. Limits: 0–500 kg, 0–100 reps. Lime is `#C8F031`; the last 10 s are orange.
- Watch layouts must fit the 40 mm and 44 mm SE 3.
- Any view taking a SwiftData model guards with `isAlive`.
- UI tests use `-uiTestInMemory`. Never tap destructive actions in a real store.
- Public repo: test fixtures use invented numbers; never commit `history.json`, exercise images or `Local.xcconfig`.
- Core tests: `cd Packages/WorkoutCore && swift test 2>&1 | xcbeautify`. Compile checks use `generic/platform=iOS Simulator` or `generic/platform=watchOS Simulator`, which start no simulator.
- **Simulators overload this Mac.** Boot them only for the steps that say so, one pair at most, and shut them down at the end of the step.
- Use the project skills: axiom-watchos (Tasks 6–9), swift-concurrency-pro (6, 7), swiftdata-pro (3, 4), swiftui-pro (8, 9), swift-testing-pro (all tests). Check Apple's docs for API details.
- Commit messages end with the attribution lines the session's instructions give.

## Review Focus

1. **Locker case:** ten sets ticked offline, the workout finished on the phone, then the Watch reconnects. All ten must be in History. Test: `ClosedWorkoutTests.tenOfflineTicksSurviveFinish` (Task 4).
2. **Phone app deleted and reinstalled:** the Watch must accept the new phone's snapshots, not ignore them as "older". Test: `PhoneSyncTests.revisionStartsFromTheClock` (Task 3).
3. **A set deleted on the phone while the Watch shows it:** ticking it must not crash, recreate it or block later commands. Test: `PhoneSyncTests.commandForDeletedSetIsAcknowledged` (Task 3).
4. **Watch app killed mid-rest and reopened after the rest ended:** it shows the set screen, not a finished countdown. Test: `WatchStoreTests.reopeningAfterRestShowsSet` (Task 5).
5. **An exercise with no history** (blank weight and reps): the Watch can fill it in and tick it; it can't tick it blank. Test: `WatchStoreTests.blankSetNeedsReps` (Task 5).

## File map

| File | Responsibility |
|---|---|
| Core `Session/RestTimer.swift` | also start, owner, last change |
| Core `Watch/WorkoutSnapshot.swift` | the values sent to the Watch |
| Core `Watch/SnapshotBuilder.swift` | `Workout` → snapshot values |
| Core `Watch/SetQueue.swift` | current and next row, labels |
| Core `Watch/WatchCommand.swift` | the changes sent to the phone |
| Core `Watch/SnapshotOverlay.swift` | snapshot + unsent commands |
| Core `Watch/PhoneSync.swift`, `PhoneSync+Apply.swift` | change log, applying commands |
| Core `Watch/ClosedWorkouts.swift` | late ticks for closed workouts |
| Core `Watch/AlertPolicy.swift` | which device alerts, and when |
| Core `Watch/WatchStore.swift` | the Watch app's state and actions |
| Core `Watch/WatchPayload.swift` | encoding both ways, shared by the two apps |
| Core `Watch/RestDisplay.swift` | rest digits and redraw times |
| `App/Watch/WatchLink.swift` | the phone's `WCSession` |
| `Watch/WatchConnection.swift`, `Watch/WatchRestNotifications.swift` | the Watch's `WCSession` and alert |
| `Watch/WatchRootView.swift`, `SetScreen.swift`, `ValueBox.swift`, `NextSetCard.swift`, `RestScreen.swift`, `WatchTheme.swift`, `SampleWorkout.swift` | Watch screens |

Core paths are under `Packages/WorkoutCore/Sources/WorkoutCore/`; tests go in `Packages/WorkoutCore/Tests/WorkoutCoreTests/`.

---

### Task 1: Snapshot values and the current/next rule

**Files:**
- Modify: `Session/RestTimer.swift`, `Display/WorkoutSummary.swift` (`nextUpLabel`)
- Create: `Watch/WorkoutSnapshot.swift`, `Watch/SnapshotBuilder.swift`, `Watch/SetQueue.swift`
- Test: `RestTimerTests.swift`, `WorkoutSummaryTests.swift` (modify); `SetQueueTests.swift`, `SnapshotBuilderTests.swift` (create)

**Interfaces — Produces** (all value types `public`, `Codable`, `Equatable`, `Sendable`):
- `enum RestOwner: String { case phone, watch }`
- `RestTimer` gains `startedAt: Date`, `owner: RestOwner`, `changedAt: Date`; `init(setID:startedAt:seconds:nextLabel:owner: = .phone)` sets `changedAt = startedAt`; `adding(seconds:now:)` sets `changedAt = now`; new `ending(at: Date, changedAt: Date) -> RestTimer` (the end never moves before `changedAt`); `fractionLeft(at: Date) -> Double` = remaining ÷ (endsAt − startedAt), clamped 0…1, and 0 when the length is 0.
- `SetValues` becomes `Codable`.
- `struct WorkoutSnapshot { static let currentVersion = 1; version: Int; revision: Int; workout: Info?; rest: RestTimer?; appliedCommandIDs: [UUID] }`
- `WorkoutSnapshot.Info { id: UUID; title: String; planDayID: UUID?; startedAt: Date; exercises: [Slot] }`
- `WorkoutSnapshot.Slot { id: UUID; exerciseID: UUID?; name: String; kind: ExerciseKind; sortOrder: Int; targetSets: Int; repRangeLow: Int?; repRangeHigh: Int?; restSeconds: Int; notes: String; rows: [Row] }`
- `WorkoutSnapshot.Row { id: UUID; number: Int; setCount: Int; setIndex: Int; rowOrder: Int; type: SetType; side: Side?; values: SetValues; completedAt: Date?; restAfterTick: Int?; valuesChangedAt: Date?; tickChangedAt: Date? }`. `number` = `WorkoutSession.setNumber`; `setCount` = the exercise's normal sets, an L/R pair counting once; `restAfterTick` = `RestRules.restSeconds(afterTicking:)`.
- `@MainActor enum SnapshotBuilder { static func info(for workout: Workout) -> WorkoutSnapshot.Info }` (change times nil).
- `struct QueuedSet: Equatable, Sendable { slot: WorkoutSnapshot.Slot; row: WorkoutSnapshot.Row }` with
  - `title`: "Set 2 of 3", "Set 2 of 3 · L", "Warm-up", "Drop set" (" · L"/" · R" added for a side);
  - `nextLabel`: "Set 3 · Lat Pulldown", "Set 1 L · …", "Warm-up · …", "Drop set · …";
  - `valuesText`: "70 kg × 10", "BW × 12", "15 min · 5.5 km/h"; a missing number reads "–".
- `enum SetQueue { static func current(in: [Slot]) -> QueuedSet?; static func next(in: [Slot]) -> QueuedSet? }`. `next` is `current` after treating the current row as ticked last.

**Rule for `current`:** the slot holding the latest `completedAt`, if it has unticked rows; otherwise the first slot in order with unticked rows. Inside a slot: the first unticked row after the last ticked row in row order; if none, the first unticked row. Equal `completedAt`: the later slot, then the later row.

- [ ] **Step 1: Write failing tests**

```swift
// SetQueueTests — helper slot(_ name: String, ticked: [Int: Date], rows: Int) builds plain rows.
@Test func startsAtTheFirstRow()            // current = A row 0, next = A row 1
@Test func staysWithTheExerciseTickedLast() // A row 0 ticked t0, C row 0 ticked t1 → current = C row 1
@Test func returnsToTheFirstUnfinished()    // C complete at t2 → current = A row 1
@Test func skippedWarmUpDoesNotBlock()      // [warm-up unticked, set 1 ticked, set 2] → current = set 2
@Test func skippedRowIsOfferedLast()        // rows 0 and 2 ticked, row 1 not → current = row 1
@Test func leftThenRight()                  // L ticked → current title "Set 1 of 3 · R"
@Test func nextCrossesToAnotherExercise()   // last row of A → next.nextLabel == "Set 1 · B"
@Test func nothingLeft()                    // all ticked → current and next are nil
@Test func lastRowHasNoNext()               // one unticked row in all → next == nil

// SnapshotBuilderTests, from the seed plan's Pull day
@Test func rowsCarryRestRules()   // left row restAfterTick nil, right row = slot.restSeconds; drop set nil; walk nil
@Test func numbersAndCounts()     // "1, D, 2": numbers 1, _, 2 and setCount 2
@Test func wholePlanStaysSmall()  // every seed day's snapshot + 200 command ids encodes to < 50_000 bytes

// RestTimerTests
@Test func fractionLeft()         // 90 s: 1 at start, 0.5 at 45 s, 0 at 90 s; +15 at 45 s → 60/105
@Test func endingNeverBeforeNow() // ending(at: t0, changedAt: t0+30).endsAt == t0+30
```
  Change `nextUpLabelSkipsWarmups` to `nextUpLabelIncludesWarmups`, expecting `"Warm-up · Lat Pulldown"`. All other `nextUpLabel` expectations stay as they are.
- [ ] **Step 2:** Run `swift test --filter "SetQueueTests|SnapshotBuilderTests|RestTimerTests|WorkoutSummaryTests"`. Expected: build fails, types missing.
- [ ] **Step 3: Implement.** `nextUpLabel(workout)` becomes `SetQueue.current(in: SnapshotBuilder.info(for: workout).exercises)?.nextLabel`.
- [ ] **Step 4:** Run all core tests. Expected: PASS.
- [ ] **Step 5:** Commit `Add the Watch snapshot and one rule for the current set`.

### Task 2: Commands and the overlay

**Files:**
- Create: `Watch/WatchCommand.swift`, `Watch/SnapshotOverlay.swift`
- Test: `SnapshotOverlayTests.swift`

**Interfaces:**
- Consumes: Task 1.
- Produces:
  - `struct WatchCommand: Codable, Equatable, Identifiable, Sendable { id: UUID; workoutID: UUID; madeAt: Date; action: Action }`
  - `enum WatchCommand.Action { case tick(setID: UUID, values: SetValues, valuesChangedAt: Date?); case edit(setID: UUID, values: SetValues); case setRestEnd(setID: UUID, endsAt: Date); case skipRest(setID: UUID) }`
  - `enum ChangeRules { static func valuesApply(changedAt: Date?, over recorded: Date?) -> Bool; static func tickApplies(madeAt: Date, over recorded: Date?) -> Bool; static func rest(afterTickOf setID: UUID, at: Date, seconds: Int?, nextLabel: String, owner: RestOwner, replacing: RestTimer?, now: Date) -> RestTimer? }`. The phone (Task 3) uses the same functions, so both sides always agree.
  - `extension WorkoutSnapshot { func overlaying(_ commands: [WatchCommand], now: Date) -> WorkoutSnapshot }`

**Rules:** `valuesApply` is false for a nil `changedAt`, true when nothing is recorded, otherwise strictly newer. `tickApplies` is true when nothing is recorded, otherwise strictly newer. `rest(afterTickOf:…)` returns the new rest (`startedAt` = tick time), except: `seconds` nil keeps `replacing`; a rest already over at `now` keeps `replacing`; a `replacing` that started later is kept. Rest commands apply only when the current rest has the same `setID` and an older `changedAt`. Commands already in `appliedCommandIDs`, for another workout or for an unknown set change nothing.

- [ ] **Step 1: Write failing tests**

```swift
@Test func tickMarksTheRowAndStartsAWatchRest() // completedAt == madeAt; rest.owner == .watch; endsAt == madeAt + 90
@Test func tickOnTheLeftSideStartsNoRest()
@Test func untouchedValuesKeepThePhones()       // row 72.5 kg, tick(70, valuesChangedAt: nil) → ticked, 72.5
@Test func newerPhoneEditBeatsAnOlderWatchEdit()
@Test func newerWatchEditBeatsAnOlderPhoneEdit()
@Test func alreadyAppliedCommandIsIgnored()
@Test func restChangeForAnEarlierRestIsIgnored()
@Test func olderSkipDoesNotUndoANewerChange()   // rest.changedAt t+20, skip madeAt t+10 → rest kept
@Test func skipRemovesTheRest()
@Test func tickWhoseRestIsOverStartsNone()      // madeAt = now − 300, 90 s → rest nil
@Test func olderTickKeepsANewerRest()
@Test func unknownSetOrWorkoutChangesNothing()
@Test func commandsRoundTripThroughJSON()       // all four actions
```
- [ ] **Step 2:** Run `swift test --filter SnapshotOverlayTests`. Expected: build fails.
- [ ] **Step 3: Implement** the types above. The rest's `nextLabel` is `SetQueue.current` of the exercises after the tick, or "".
- [ ] **Step 4:** Run the same filter. Expected: PASS.
- [ ] **Step 5:** Commit `Add Watch commands and the overlay of unsent changes`.

### Task 3: The phone applies commands

**Files:**
- Create: `Watch/PhoneSync.swift`, `Watch/PhoneSync+Apply.swift`
- Test: `PhoneSyncTests.swift`

**Interfaces:**
- Consumes: Tasks 1–2; `WorkoutSession.tick(_:at:in:)`, `WorkoutSession.unfinished(in:)`.
- Produces:
  - `@MainActor protocol RestHolding: AnyObject { var timer: RestTimer? { get }; func replace(with timer: RestTimer?) }`
  - `@MainActor final class PhoneSync { init(context: ModelContext, rest: any RestHolding, defaults: UserDefaults) }`
  - `func storeChanged(now: Date) throws -> WorkoutSnapshot?`: call after every save or rest change; returns the snapshot to send, or nil when nothing the Watch sees has changed.
  - `func receive(_ commands: [WatchCommand], now: Date) throws -> WorkoutSnapshot`
  - `func currentSnapshot(now: Date) throws -> WorkoutSnapshot`
- State is one `Codable` record in `defaults` under `"phoneSync"`: last `Info`, per-set `valuesChangedAt` / `tickChangedAt`, last revision, the last 200 applied command ids. The per-set times are cleared when a different workout starts.

**How it works:** `storeChanged` compares the new `Info` with the last one. A row whose values differ gets `valuesChangedAt = now`; a row whose `completedAt` differs gets `tickChangedAt = now`. This catches every phone edit without touching the views. `receive` handles commands in `madeAt` order, writes the command's own times into the record and updates the last `Info`, so its own save is not mistaken for a phone edit. Its save and its `rest.replace` can call `storeChanged` back while it is still running: that inner call returns nil. Revision = max(last + 1, `now` in milliseconds since 1970).

Tick on an already ticked row: keep the earlier `completedAt`, apply values by `ChangeRules`, start no rest. A tick on a row that would still have no reps (or minutes) is acknowledged, logged and dropped. Every received id is recorded as applied, whatever the outcome. A thrown save error records nothing, so the Watch retries.

- [ ] **Step 1: Write failing tests** (in-memory `makeContext()`, a `FakeRest`, a throwaway `UserDefaults` suite)

```swift
@Test func tickLogsTheSetAndStartsAWatchOwnedRest() // completedAt == madeAt, values saved, FakeRest.timer?.owner == .watch
@Test func tickRecordsActualRestOnThePreviousSet()  // same result as WorkoutSession.tick
@Test func sameCommandTwiceChangesNothing()
@Test func commandsArrivingOutOfOrder()             // set 2's tick received before set 1's → both ticked, own times
@Test func phoneEditThenOlderWatchTick()            // tick kept, phone's 72.5 kg kept
@Test func phoneUntickBeatsAnOlderWatchTick()
@Test func bothTickedKeepsTheEarlierTime()
@Test func staleSkipKeepsThePhonesNewerRest()
@Test func commandForDeletedSetIsAcknowledged()     // id in appliedCommandIDs, the next command still works
@Test func blankTickIsAcknowledgedAndDropped()
@Test func unchangedStoreSendsNothing()             // a second storeChanged returns nil
@Test func finishingSendsNoWorkout()                // snapshot.workout == nil
@Test func revisionStartsFromTheClock()             // empty defaults → revision ≥ now in ms; always increases
@Test func callbacksDuringReceiveAreNotPhoneEdits() // FakeRest calls storeChanged from replace → nil, change times stay the command's
@Test func recordSurvivesRelaunch()                 // a new PhoneSync on the same defaults still ignores a replay
```
- [ ] **Step 2:** Run `swift test --filter PhoneSyncTests`. Expected: build fails.
- [ ] **Step 3: Implement.**
- [ ] **Step 4:** Run all core tests. Expected: PASS.
- [ ] **Step 5:** Commit `Apply Watch changes to the phone's workout`.

### Task 4: Late ticks for a closed workout

**Files:**
- Create: `Watch/ClosedWorkouts.swift`
- Modify: `Watch/PhoneSync.swift`, `Watch/PhoneSync+Apply.swift`
- Test: `ClosedWorkoutTests.swift`

**Interfaces:**
- Consumes: Task 3.
- Produces: `struct ClosedWorkout: Codable, Sendable { info: WorkoutSnapshot.Info; closedAt: Date; ending: Ending }`, `enum Ending { case finished, discardedEmpty, discarded }`; `PhoneSync` keeps the 3 newest, each for 7 days. No new public API: `storeChanged` notices the closing, `receive` does the recovery.

**Rules:** when the last `Info`'s workout is no longer unfinished: found with `finishedAt` → `.finished`; gone and that `Info` had no ticked row → `.discardedEmpty`; gone otherwise → `.discarded`.
- `.finished`, workout still in the store: recreate a missing row, and its slot if needed, from the saved `Info`, ticked at `madeAt`; then `WorkoutSession.renumber`. If the tick is later than `finishedAt`, move `finishedAt` to it and recompute `durationMinutes`. A row that still exists follows Task 3's rules.
- `.discardedEmpty`: recreate the workout (title, plan day, start, source `.app`) with the slot and row, finished at its last tick; the entry becomes `.finished`.
- `.discarded`, or a finished workout since deleted from History: acknowledge and drop.
- A slot whose `Exercise` no longer exists: acknowledge, log and drop. Late ticks never start a rest.

- [ ] **Step 1: Write failing tests**

```swift
@Test func tenOfflineTicksSurviveFinish()       // 1 phone tick, finish, 10 late ticks → 11 completed sets, right exercises and order
@Test func lateTickExtendsTheWorkout()          // finishedAt == madeAt, durationMinutes recomputed
@Test func earlierLateTickKeepsTheEnd()
@Test func emptyDiscardComesBack()              // one finished workout, same title and planDay, one set
@Test func finishAndStartKeepsLateTicks()       // empty workout discarded, another started: old tick goes to the old one
@Test func chosenDiscardStaysDiscarded()
@Test func deletedFromHistoryStaysDeleted()
@Test func expiresAfterSevenDaysAndThreeWorkouts()
@Test func lateTickTwiceAddsOneSet()
@Test func lateTickStartsNoRest()
```
- [ ] **Step 2:** Run `swift test --filter ClosedWorkoutTests`. Expected: FAIL, late ticks are dropped.
- [ ] **Step 3: Implement.**
- [ ] **Step 4:** Run all core tests. Expected: PASS.
- [ ] **Step 5:** Commit `Keep Watch ticks that arrive after a workout is closed`.

### Task 5: Alert policy and the Watch's state

**Files:**
- Create: `Watch/AlertPolicy.swift`, `Watch/WatchStore.swift`
- Test: `AlertPolicyTests.swift`, `WatchStoreTests.swift`, `SyncScenarioTests.swift`

**Interfaces:**
- Consumes: Tasks 1–4.
- Produces:
  - `enum AlertPolicy { static func alertTime(on device: RestOwner, rest: RestTimer?, peerReachable: Bool, hasUnconfirmedTimeChange: Bool, now: Date) -> Date? }`
  - `@MainActor protocol CommandSending: AnyObject { var isPhoneReachable: Bool { get }; func send(_ commands: [WatchCommand]) }`
  - `@MainActor protocol RestAlerting: AnyObject { func schedule(at date: Date, body: String); func cancel() }`
  - `enum WatchScreen: Equatable { case noWorkout, allDone, set(QueuedSet, next: QueuedSet?), rest(RestTimer, next: QueuedSet?) }`
  - `enum ValueField { case weight, reps, minutes, speed, incline }`
  - `@Observable @MainActor final class WatchStore { init(fileURL: URL, sender: any CommandSending, alerts: any RestAlerting) }` with `screen(at: Date) -> WatchScreen`, `isOffline: Bool`, `canTick: Bool`, `tick(now:)`, `turn(_ field: ValueField, steps: Int, now:)`, `changeRest(by seconds: Int, now:)`, `skipRest(now:)`, `flushEdits(now:)`, `receive(_ snapshot: WorkoutSnapshot, now:)`, `phoneReachabilityChanged(now:)`, `resend()`

**`AlertPolicy`:** nil without a rest or when it is over. The owner gets `endsAt`. The other device gets nil, except `endsAt` when it changed the time and the owner has not confirmed (`hasUnconfirmedTimeChange && !peerReachable`), and, on the Watch only, `endsAt` when the phone owns the rest and is unreachable.

**`WatchStore`:**
- `turn` starts from the shown value. Weight step 0.5, and one step below 0 gives nil (BW); one step up from nil gives 0. Blank reps start at `repRangeLow ?? 8` on the first step. Values stay inside the limits.
- `turn` and `changeRest` show at once but are only queued by `flushEdits` (the view calls it 1 s after the last change) or by a tick. A new edit of the same set, or a new end for the same rest, replaces the unsent one.
- A command leaves the queue only when a snapshot lists its id. A snapshot older than the one held, or with an unknown `version`, is ignored.
- After every change: save to `fileURL`, then call `schedule` or `cancel` if `AlertPolicy`'s answer changed.
- `isOffline` = phone unreachable or commands still queued more than 5 s after they were made.
- During a rest the `next` of `.rest` is `SetQueue.current` (the set about to be done); on the set screen it is `SetQueue.next`.

- [ ] **Step 1: Write failing tests**

```swift
// AlertPolicyTests: one parameterised test over the design's alert table and exceptions
// (device, owner, peerReachable, hasUnconfirmedTimeChange) → alerts or not:
// (.phone,.phone,any,false)→yes  (.watch,.phone,true,false)→no   (.watch,.phone,false,false)→yes
// (.watch,.watch,any,any)→yes    (.phone,.watch,any,false)→no    (.phone,.watch,false,true)→yes
// (.phone,.watch,true,true)→no   (.watch,.phone,true,true)→no

// WatchStoreTests (FakeSender, FakeAlerts, temporary file)
@Test func tickShowsRestAtOnceAndSchedulesTheBuzz() // rest screen, next = set 3, alert at now + 90, one command sent
@Test func confirmedTickLeavesTheQueue()            // and the alert stays scheduled: the Watch owns it
@Test func oldSnapshotIsIgnored()
@Test func blankSetNeedsReps()                      // canTick false → turn(.reps, 1) → repRangeLow → canTick true
@Test func weightStepsToBodyweightAndBack()         // 0.5 → 0 → nil → 0
@Test func turningIsSentOnceAfterFlush()            // 5 turns + flush → one edit command with the last value
@Test func tickCarriesUnflushedEdits()              // valuesChangedAt == time of the last turn
@Test func skipOnThePhoneCancelsTheBuzz()           // snapshot without a rest → alerts.cancel called
@Test func reopeningAfterRestShowsSet()             // a new store on the same file, now after endsAt → .set
@Test func phoneGoneDuringAPhoneRestSchedulesABuzz()// and coming back cancels it

// SyncScenarioTests: a real PhoneSync and WatchStore joined by a FakeLink that can drop, delay and duplicate
@Test func tenTicksOfflineThenReconnect()           // phone has 10 ticks at their own times; queue empty; screens agree
@Test func lostAnswersAreRetriedOnce()              // sets counted once
@Test func bothDevicesTickDifferentSetsOffline()
```
- [ ] **Step 2:** Run `swift test --filter "AlertPolicyTests|WatchStoreTests|SyncScenarioTests"`. Expected: build fails.
- [ ] **Step 3: Implement.**
- [ ] **Step 4:** Run all core tests. Expected: PASS.
- [ ] **Step 5:** Commit `Add the Watch's workout state and the alert rule`.

### Task 6: Connect the iPhone app

**Files:**
- Create: `App/Watch/WatchLink.swift`, Core `Watch/WatchPayload.swift`
- Modify: `App/WorkoutApp.swift`, `App/RootView.swift`, `App/Workout/AppState.swift`, `App/Workout/RestController.swift`, `App/Workout/SetRowView.swift:183`
- Test: `WatchPayloadTests.swift`, existing UI tests

**Interfaces:**
- Consumes: `PhoneSync`, `RestHolding`, `AlertPolicy`.
- Produces: `@MainActor final class WatchLink { init(container: ModelContainer, rest: RestController) ; func start() }`. Messages, replies, application context and user info all use one key, `"payload"`, holding JSON `Data`: `[WatchCommand]` from the Watch, `WorkoutSnapshot` from the phone. Core's `enum WatchPayload` holds this, shared with Task 7: `static let key`, `encode(_ snapshot: WorkoutSnapshot) throws -> [String: Any]`, `encode(_ commands: [WatchCommand]) throws -> [String: Any]`, `snapshot(from: [String: Any]) -> WorkoutSnapshot?`, `commands(from: [String: Any]) -> [WatchCommand]?`.

- [ ] **Step 1: `WatchPayload`**, test first: `snapshotRoundTrip`, `commandsRoundTrip`, `junkGivesNil` (missing key, wrong type, broken JSON). Run `swift test --filter WatchPayloadTests`. Expected: build fails, then PASS once written.
- [ ] **Step 2: `RestController`** conforms to `RestHolding`. `replace(with:)` stores, persists and reschedules. Its notification now follows `AlertPolicy.alertTime(on: .phone, …)`, with `peerReachable` from a closure `isWatchReachable` (default `{ true }`). Every change calls `onChange: (() -> Void)?`. `start` keeps its signature and makes a phone-owned rest. `adjust` on a Watch-owned rest marks the time change unconfirmed if the Watch is unreachable; that mark clears when the Watch becomes reachable or the rest is replaced. `clearEnded` still leaves a due notification alone.
- [ ] **Step 3: Move ownership up.** `WorkoutApp.init` creates `AppState`, calls `rest.restore()`, then creates and starts `WatchLink`; `RootView` receives `AppState` instead of making it, and its `.task` no longer restores the rest. This must work when the system launches the app in the background with no scene. With `-uiTestInMemory`, or when `WCSession.isSupported()` is false, no `WatchLink` is made.
- [ ] **Step 4: `WatchLink`.** Observe `ModelContext.didSave` for `container.mainContext` only, and `rest.onChange`; call `storeChanged` straight away each time (it must see the rows before a later save removes them), and send the newest result after 0.3 s without another. Send with `updateApplicationContext`, plus `sendMessage` when `isReachable`; only when activated and `isWatchAppInstalled`. Delegate methods are `nonisolated`, decode off the main actor and hop to it; answer a message's reply handler with the new snapshot. Accept commands from `didReceiveMessage` and `didReceiveUserInfo`. Re-activate in `sessionDidDeactivate`. Send the current snapshot on activation and when reachability returns. Log failures with `Logger.workout`; never show them.
- [ ] **Step 5:** Compile: `xcodebuild -project Workout.xcodeproj -scheme Workout -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build | xcbeautify`. Expected: succeeds with no new warnings.
- [ ] **Step 6:** Boot **one** iPhone simulator, run the `WorkoutUITests` target, shut it down. Expected: PASS, including the rest bar in `testLogFirstSetAndFinish`.
- [ ] **Step 7:** Commit `Send the workout to the Watch and accept its changes`.

### Task 7: Connect the Watch app

**Files:**
- Modify: `project.yml` (`WorkoutWatch`: add `dependencies: [{package: WorkoutCore}]`; leave the embed line commented), `Watch/WorkoutWatchApp.swift`
- Create: `Watch/WatchConnection.swift`, `Watch/WatchRestNotifications.swift`, `Watch/SampleWorkout.swift`, `Watch/WatchRootView.swift`, `Watch/WatchTheme.swift`

**Interfaces:**
- Consumes: `WatchStore`, `CommandSending`, `RestAlerting`, `WatchPayload`.
- Produces: `WatchRootView(store: WatchStore)`, switching on `store.screen(at:)`; `WatchTheme.lime`; `SampleWorkout.snapshot(_ start: SampleStart, at: Date)` with `enum SampleStart { case set, rest, oneSided, cardio }` (Pull: Lat Pulldown at set 2 of 3, Single-Arm Cable Lat Pulldown, a walk; invented numbers).

- [ ] **Step 1: `WatchConnection`** implements `CommandSending`. `send` hands each command once to `transferUserInfo`, and also sends the whole queue with `sendMessage` when reachable, passing the reply's snapshot to the store. Resend on activation, on regained reachability and when the scene becomes active. `isPhoneReachable` is true until the session has activated, so launching never flashes "offline". Handle `.backgroundTask(.watchConnectivity)`: return only once the session is activated and `hasContentPending` is false.
- [ ] **Step 2: `WatchRestNotifications`** implements `RestAlerting`: one local notification with identifier `"rest"`, title "Rest over", body "next: …" or "Rest over", default sound, replacing any pending one. Ask permission on the first `schedule`. Its delegate returns `[.banner, .sound]`, so the wrist also buzzes with the app on screen. Set the delegate in the app's `init`.
- [ ] **Step 3: `WatchRootView`** shows the two message states with the exact text "Start a workout on your iPhone" and "All sets done. Finish on your iPhone.", the `iphone.slash` symbol labelled "Phone not connected" when `store.isOffline`, and a plain placeholder for the set and rest screens. It wakes itself at the rest's end to leave the rest screen.
- [ ] **Step 4:** `-sampleWorkout` starts with `SampleWorkout` and a sender that does nothing; `-sampleRest` starts mid-rest; `-sampleOneSided` and `-sampleCardio` start at the one-sided exercise and at the walk. The real state is saved in Application Support; samples use a temporary file.
- [ ] **Step 5:** Run `xcodegen`, then compile both schemes for the generic simulator destinations. Expected: both succeed, and `git diff project.yml` shows only the dependency.
- [ ] **Step 6:** Commit `Connect the Watch app to the phone`.

### Task 8: The set screen

**Files:**
- Create: `Watch/SetScreen.swift`, `Watch/ValueBox.swift`, `Watch/NextSetCard.swift`
- Modify: `Watch/WatchRootView.swift`

**Interfaces:**
- Consumes: `WatchStore`, `QueuedSet`, `ValueField`.
- Produces: `NextSetCard(next: QueuedSet, currentSlotID: UUID?)`, used again in Task 9.

- [ ] **Step 1: Layout (mockup B).** Title from `QueuedSet.title`, exercise name on one line (it may shrink to 80 %, then truncates), weight box, reps box and a round 50 pt lime tick in one row, card at the bottom. The card reads "Next set", `valuesText`, then "Set 3 of 3", or "Set 1 · Seated Cable Row" for another exercise. No card when `next` is nil.
- [ ] **Step 2: Cardio.** Three boxes (min, km/h, %), a wide tick below, and the next set as one line.
- [ ] **Step 3: Crown.** Tapping a box focuses it (lime outline) and the Crown calls `store.turn` once per detent; `flushEdits` runs 1 s after the last turn. Nothing is focused when a new set appears, so a brushed Crown changes nothing.
- [ ] **Step 4: Tick.** Disabled when `!store.canTick`; `.handGestureShortcut(.primaryAction, isEnabled: store.canTick)`; accessibility label "Tick set". Boxes are labelled "Weight", "Reps", "Minutes", "Speed", "Incline" with their value, and support VoiceOver's adjustable action.
- [ ] **Step 5: Check the look.** Boot the 40 mm SE 3 alone, take screenshots with `-sampleWorkout`, `-sampleOneSided` and `-sampleCardio`; shut it down; repeat for 44 mm. Expected: nothing clipped or overlapping, including "Single-Arm Cable Lat Pulldown" and the cardio layout. Show the user the screenshots.
- [ ] **Step 6:** Commit `Add the Watch set screen`.

### Task 9: The rest screen

**Files:**
- Create: `Watch/RestScreen.swift`
- Modify: `Watch/WatchRootView.swift`

**Interfaces:**
- Consumes: `RestTimer.fractionLeft(at:)`, `NextSetCard`, `store.changeRest`, `store.skipRest`.
- Produces in Core `Watch/RestDisplay.swift`: `enum RestDisplay { static func clock(_ remaining: TimeInterval, showsSeconds: Bool) -> String; static func updateDates(from: Date, endsAt: Date, lowFrequency: Bool) -> [Date] }`

- [ ] **Step 1: Write failing tests** (`RestDisplayTests`)

```swift
@Test func clockRoundsUp()        // 83.4 → "1:24"; 0 → "0:00"; 83.4 without seconds → "2 min"
@Test func normalUpdatesEverySecond()     // 90 s left → 91 dates, 1 s apart, the last == endsAt
@Test func wristDownUpdatesEveryMinute()  // 150 s left → at 150, 120 and 60 left, then every second to endsAt
```
- [ ] **Step 2:** Run `swift test --filter RestDisplayTests`. Expected: build fails. Implement `RestDisplay`. Expected: PASS.
- [ ] **Step 3: Screen.** Large white digits, −15 / Skip / +15, `NextSetCard`, and a 6 pt line along the screen's rounded edge trimmed to `fractionLeft`, starting at the top and shrinking; lime, orange for the last 10 s, dimmed when `isLuminanceReduced`. Drive it from one `TimelineView` whose schedule uses `RestDisplay.updateDates`; hide seconds when the cadence is `.minutes`. No `withAnimation`, no `.animation` schedule, no `Timer`.
- [ ] **Step 4: Crown** changes the rest 5 s per detent; `flushEdits` runs 1 s after the last change. The buttons use the same call with ±15. No Double Tap shortcut here. The digits are labelled for VoiceOver, for example "Rest, 1 minute 24 seconds left".
- [ ] **Step 5: Check the look** with `-sampleRest` on 40 mm, then 44 mm, one at a time, as in Task 8. Expected: the edge line follows the screen corners and nothing sits on top of it. Show the user both.
- [ ] **Step 6:** Commit `Add the Watch rest screen`.

### Task 10: Whole-slice check and hand-off

**Files:**
- Modify: `docs/spec.md` (§2 item 2, §4 item 5, §7 slice 4 "as built"), `README.md` (Watch section and manual checklist)
- Create: `docs/slices/slice-4-handoff.md`

**Simulator connection:** Watch → phone only; follow the recipe in "Connection check" below.

- [ ] **Step 1:** Run all core tests and both compile checks. Expected: PASS.
- [ ] **Step 2: Phone and Watch together**, using the connection check's recipe. Boot one iPhone 17e + SE 3 (44 mm) pair, then check from the Watch: tick → the phone shows the tick and the rest; edit; ±15 and Skip; quit the phone app and tick; quit and reopen the Watch app mid-rest. Then, from the phone: tick, edit, and finish, each showing on the Watch after its next message is answered. Shut both down. Record each result, including failures.
- [ ] **Step 3: iPhone.** Install on the user's iPhone through the Xcode MCP (embedding off). The user checks: existing plan and history intact, the rest bar and "Rest over" work, and the phone auto-locks with a workout open.
- [ ] **Step 4: Docs.** Spec: "the device you tick on owns the rest's alert", ±15 / Skip instead of +30 / pause / skip. Hand-off: what shipped, rulings, what was not verified, the design's "Pending the real Watch" list, and the exact registration follow-up steps. State plainly that the spec §8 check is **pending registration**.
- [ ] **Step 5:** Commit `Slice 4: docs and hand-off`. Then superpowers:finishing-a-development-branch: merge to `main`, and ask before pushing.

## Connection check

Done 2026-12-25 with throwaway apps, outside the repo. Result: **Watch → phone works in the simulator, including the phone's replies (8 messages, 8 replies, 10 contexts). Phone → Watch does not:** the phone keeps reporting `isWatchAppInstalled == false`.

Why earlier tries failed:
- The iOS 27.3 simulator did not start the services the phone needs to list the Watch's apps (`appconduitd` and others in the runtime's `System/Library/NanoLaunchDaemons`), so the phone's `WCSession` never activated. This happened on all pairs tried, on a heavily loaded Mac. Starting them by hand fixes the phone's side; the same commands were rejected on the Watch.
- The test apps were built with signing off, so their code identity was not their bundle id. With ad-hoc signing on a new pair, the Watch saw the phone app.

Recipe for Task 10, on a pair made with `simctl create` and `simctl pair`:
1. Build with ad-hoc signing (`CODE_SIGN_IDENTITY=-`, never `CODE_SIGNING_ALLOWED=NO`) and the Watch app embedded. Uncomment the embed line **locally only**, then restore it and confirm `git diff project.yml` is empty.
2. Boot the phone, then the Watch. On the phone run `simctl spawn <phone> launchctl enable user/501/<service>` and `launchctl bootstrap user/501 <plist>` for each plist in `NanoLaunchDaemons`, then `launchctl kickstart -k user/501/com.apple.wcd`.
3. Install both apps after that, then launch them.

What this lets Task 10 check: everything the Watch starts (tick, edit, ±15, Skip), with the phone's reply updating the Watch. Changes the phone starts reach the Watch only in a reply, so live phone → Watch updates are covered by `SyncScenarioTests` and go on the real-Watch list.
