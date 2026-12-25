# Slice 7a: Lock Screen Rest Timer Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Live Activity ("the card") shows the rest countdown, the next set and a Skip button on the Lock Screen for the whole workout.

**Architecture:** WorkoutCore turns the workout and the rest into a plain value, `WorkoutCard`, and `WorkoutCardController` keeps the card on screen equal to it. The controller talks to a small protocol, so all its decisions are unit tested. The app implements that protocol with ActivityKit; a new widget extension draws the card.

**Tech Stack:** Swift 6, SwiftUI, SwiftData, ActivityKit, WidgetKit, AppIntents, Swift Testing, xcodegen.

**Spec:** `docs/superpowers/specs/2026-12-25-slice-7a-lock-screen-timer-design.md`

## Global Constraints

- iOS 27.0 minimum. Apple frameworks only, $0. No push, App Group or other capability. No data-model change.
- Edit `project.yml`, never the `.pbxproj`; run `xcodegen` after changing it or adding a file. Watch embedding stays off.
- The card never passes an `AlertConfiguration`: "Rest over" stays the only alert.
- Skip is the only button. No −15 / +15 on the card.
- A card that can't start is logged (`Logger.workout`); the workout carries on.
- UI tests (`-uiTestInMemory`) never create a card. Tests and previews use made-up names and numbers (public repo).
- **Don't boot a simulator.** Compile check: `set -o pipefail; xcodebuild build-for-testing -project Workout.xcodeproj -scheme Workout -destination 'generic/platform=iOS Simulator' | xcbeautify --quiet` (expected: succeeds, no new warnings).
- Package tests: `cd Packages/WorkoutCore && swift test` (528 passing at the start).
- Check Apple APIs with `DocumentationSearch`. Skills: swift-testing-pro, swift-concurrency-pro, swiftui-pro, axiom-watchos.
- Commit messages end with the session's attribution line.

## Review Focus

1. **Ticking a set saves, then starts the rest:** the card gets one update with both, not a flash of "Next" first. (Task 2)
2. **The card is swiped away while the phone is locked, then a Watch change arrives:** nothing is tried in the background; the card is back when the app is next active. (Task 2)
3. **A card is left over from a workout that is no longer the active one:** it is removed and a new one started, never two. (Task 2)
4. **Skip is tapped after the rest ran out:** the "Rest over" notification that is due isn't removed. (Task 2)
5. **The next set has no weight or no reps yet:** the card reads "BW × 12" or "50 kg × –", as on the Watch, never blank. (Task 1)

## File Structure

| File | Responsibility |
|---|---|
| `Packages/WorkoutCore/Sources/WorkoutCore/Card/WorkoutCard.swift` | What the card shows, made from the workout and the rest |
| `…/Card/WorkoutCardShowing.swift` | The protocol between the controller and ActivityKit |
| `…/Card/WorkoutCardController.swift` | Starts, updates and ends the card |
| `…/Card/WorkoutCardLink.swift` | The URL a tap on the card opens |
| `Shared/WorkoutCardAttributes.swift`, `Shared/SkipRestIntent.swift` | Compiled into both the app and the extension |
| `App/Card/ActivityCardPresenter.swift` | `WorkoutCardShowing` built on ActivityKit |
| `Widgets/WorkoutWidgets.swift`, `Widgets/WorkoutCardView.swift` | The extension: configuration, and the Lock Screen and Watch layouts |

---

### Task 1: What the card shows

**Files:** Create `Card/WorkoutCard.swift`, `Card/WorkoutCardLink.swift`; Test `Tests/WorkoutCoreTests/WorkoutCardTests.swift`

**Interfaces:**
- Consumes: `WorkoutSnapshot.Info`, `SetQueue.current(in:)`, `QueuedSet.valuesText` / `.nextLabel`, `RestTimer`.
- Produces:

```swift
public struct WorkoutCard: Codable, Hashable, Sendable {
    public enum Message: Codable, Hashable, Sendable {
        case next(values: String, label: String)   // "50 kg × 10", "Set 3 · Lat Pulldown"
        case allDone
        case noExercises(title: String)            // the workout's name
    }
    public struct Rest: Codable, Hashable, Sendable {
        public let startedAt: Date
        public let endsAt: Date
        public var interval: ClosedRange<Date>     // never traps: starts at min(startedAt, endsAt)
    }
    public let message: Message
    public let rest: Rest?                         // nil when none is running
    public init(message: Message, rest: Rest?)
    public init(workout: WorkoutSnapshot.Info, rest: RestTimer?, now: Date)
}
public enum WorkoutCardLink {
    public static let url: URL                     // workout-card://open
    public static func matches(_ url: URL) -> Bool // by scheme
}
```

- [ ] **Step 1: Write the failing tests**, building `WorkoutSnapshot.Info` values by hand:
  - `restingShowsCountdownAndNextSet`: `.next(values: "50 kg × 10", label: "Set 3 · Lat Pulldown")` and the timer's two dates.
  - `noRestShowsOnlyTheNextSet`: `rest == nil`.
  - `finishedRestIsLeftOut`: `endsAt <= now` gives `rest == nil`.
  - `rightSideAfterLeft`: label `"Set 1 R · …"`; `warmUp`: `"Warm-up · …"`; `bodyweight`: `"BW × 12"`; `missingReps`: `"BW × –"`; `cardio`: `"15 min · 5.5 km/h"`.
  - `everySetTicked` → `.allDone`; `noExercises` (and exercises that have no rows) → `.noExercises(title:)`.
  - `restStillShowsAfterTheLastSet`: `.allDone` with a rest.
  - `intervalNeverTraps`: `endsAt` before `startedAt`.
  - `roundTripsAsJSON`; `linkMatchesItselfButNotAFile` (`file:///x/plan.json` → false).
- [ ] **Step 2: Run** `swift test --filter WorkoutCardTests`. Expected: doesn't compile, `WorkoutCard` not found.
- [ ] **Step 3: Implement** the interface above.
- [ ] **Step 4: Run the full package tests.** Expected: all pass.
- [ ] **Step 5: Commit** "Slice 7a: what the Lock Screen card shows"

### Task 2: Keeping the card up to date

**Files:** Create `Card/WorkoutCardShowing.swift`, `Card/WorkoutCardController.swift`; Modify `Session/RestController.swift`, `App/Watch/WatchLink.swift:40`; Test `WorkoutCardControllerTests.swift`, `RestControllerTests.swift`

**Interfaces:**
- Consumes: Task 1's `WorkoutCard`; `WorkoutSession.unfinished(in:)`; `SnapshotBuilder.info(for:)`.
- Produces:

```swift
// RestController: replaces the single `onChange` property. Listeners run in the order added.
public func addChangeListener(_ listener: @escaping () -> Void)
/// The card's Skip: `skip()` while the rest runs, `clearEnded()` once it has run out.
public func skipFromCard()

@MainActor public protocol WorkoutCardShowing: AnyObject {
    var isAllowed: Bool { get }          // Live Activities are on in Settings
    var isAppInForeground: Bool { get }
    /// The card on screen now; nil if none, swiped away, or ended by the system.
    var shown: ShownWorkoutCard? { get }
    /// Removes every other card first, so there are never two.
    func start(_ card: WorkoutCard, workoutID: UUID) throws
    func update(to card: WorkoutCard)
    /// Removes every card at once, including leftovers.
    func endAll()
    /// Returns when the system has been given every change made so far.
    func waitForChanges() async
}
public struct ShownWorkoutCard: Equatable, Sendable { public let workoutID: UUID; public let card: WorkoutCard }

@MainActor public final class WorkoutCardController {
    public init(context: ModelContext, rest: RestController, presenter: any WorkoutCardShowing)
    public func start()                  // follows saves (ModelContext.didSave) and rest changes, then refreshes
    public func refresh(now: Date = .now)
    public func appBecameActive()        // allows a new try after a failed start, then refreshes
    public func cardWasDismissed()       // refreshes
    public func skipRest() async         // skipFromCard, refresh, waitForChanges
}
```

`refresh` rules, in order: no unfinished workout → `endAll()` · a card for this workout is shown → `update` only if it differs · otherwise start one, only if `isAllowed`, `isAppInForeground` and no start has failed since `appBecameActive()`. If a card for another workout is shown and a new one can't start, `endAll()`. A failed fetch or start is logged. `endAll()` is called again only if a card is shown or it is the first refresh (leftovers).

Saves and rest changes don't refresh directly: they set one pending main-actor `Task`, so changes made together become one update. `skipRest()` refreshes at once and cancels the pending one.

- [ ] **Step 1: Write the failing tests** with a `FakePresenter` recording `[Call]` (`.start(WorkoutCard, UUID)`, `.update(WorkoutCard)`, `.endAll`), whose flags can be set and whose `start` can throw:
  - `startsForAnUnfinishedWorkout`, `updatesWhenTheNextSetChanges`, `sendsNothingWhenUnchanged`
  - `endsWhenFinished`, `endsWhenDiscarded`, `endsWhenDeleted`, `replacesTheCardWhenAnotherWorkoutStarts`
  - `takesOverALeftoverCard` (same workout: update or nothing, no start), `removesALeftoverFromAnotherWorkout`, `removesALeftoverWithNoWorkout`
  - `aSwipedAwayCardComesBackInTheForeground`, `aSwipedAwayCardWaitsInTheBackground` (then `appBecameActive()` starts it)
  - `triesNothingWhenTurnedOff`, `aFailedStartIsNotRepeatedUntilActiveAgain`
  - `aTickAndItsRestMakeOneUpdate`: tick, `rest.start(…)`, let the pending task run, expect exactly one `.update`, with a rest
  - `skipClearsTheCountdown`, `movingTheEndMovesTheCard`
  - In `RestControllerTests`: `everyListenerHearsAChange` (two listeners, both counts 1, replacing the `onChange` test), `skipFromCardCancelsARunningRest`, `skipFromCardKeepsADueNotification` (a finished rest: timer nil, `cancelCount` unchanged)
- [ ] **Step 2: Run** `swift test --filter "WorkoutCardController|RestController"`. Expected: doesn't compile.
- [ ] **Step 3: Implement.** `WatchLink` switches to `rest.addChangeListener`. Await the pending task in tests through an internal `func waitForPendingRefresh() async`, never with a sleep.
- [ ] **Step 4: Run the full package tests and the compile check.** Expected: all pass, builds.
- [ ] **Step 5: Commit** "Slice 7a: keep the Lock Screen card up to date"

### Task 3: The card itself

**Files:** Create `Shared/WorkoutCardAttributes.swift`, `Shared/SkipRestIntent.swift`, `App/Card/ActivityCardPresenter.swift`, `Widgets/WorkoutWidgets.swift`, `Widgets/WorkoutCardView.swift`; Modify `project.yml`, `App/WorkoutApp.swift`, `App/RootView.swift`, `App/Workout/AppState.swift`

**Interfaces:**
- Consumes: Tasks 1 and 2.
- Produces:

```swift
struct WorkoutCardAttributes: ActivityAttributes { typealias ContentState = WorkoutCard; let workoutID: UUID }
struct SkipRestIntent: LiveActivityIntent {          // title "Skip Rest", isDiscoverable = false
    @MainActor static var skip: (() async -> Void)?  // set by WorkoutApp.init; nil in the extension
    @MainActor func perform() async throws -> some IntentResult
}
@MainActor final class ActivityCardPresenter: WorkoutCardShowing { var onDismissed: (() -> Void)? }
// AppState
func openActiveWorkout(in context: ModelContext)     // from a tap on the card
```

- [ ] **Step 1: `project.yml`.** Add target `WorkoutWidgets`: type `app-extension`, platform iOS, same `configFiles` as `Workout`, sources `Widgets`, `Shared` and `App/Theme.swift`, dependency `WorkoutCore`, `info.path: Widgets/Info.plist` with `CFBundleDisplayName: Workout`, `CFBundleShortVersionString: $(MARKETING_VERSION)`, `CFBundleVersion: $(CURRENT_PROJECT_VERSION)`, `NSExtension.NSExtensionPointIdentifier: com.apple.widgetkit-extension`; bundle ID `io.github.kartikeya0611.workout.widgets`. In `Workout`: source `Shared`, dependency `target: WorkoutWidgets`, Info.plist key `NSSupportsLiveActivities: true`. (This exact setup signed with the free team on 2026-12-25.)
- [ ] **Step 2: Presenter.** `shown` reads the activity's `activityState` each time: only `.active` and `.stale` count. It remembers the card last sent, since ActivityKit's `content` lags. `staleDate` is the rest's end, or nil. ActivityKit's `update` and `end` are async: run them one after another in call order, inside a `UIApplication` background task so a Watch wake-up isn't suspended midway. End with `.immediate`. Watch `activityStateUpdates` and call `onDismissed` on `.dismissed`, but not for a card we ended. At creation, take over from `Activity<WorkoutCardAttributes>.activities`.
- [ ] **Step 3: Wiring in `WorkoutApp.init`,** after `rest.restore()`: when not `inMemory`, make presenter and controller, set `onDismissed` and `SkipRestIntent.skip`, call `start()`; call `appBecameActive()` on `UIApplication.didBecomeActiveNotification`. Keep the controller alive like `watchLink`.
- [ ] **Step 4: Opening from a tap.** The card's `widgetURL` is `WorkoutCardLink.url`. In `RootView.onOpenURL`, a matching URL calls `openActiveWorkout` and never reaches `openFile`. It presents the unfinished workout only if `presentedWorkout`, `editingWorkout`, `importRequest`, `planEditor`, `demo` and `pendingEnd` are all nil; otherwise it does nothing.
- [ ] **Step 5: Views** (the approved mockup, option B). Lock Screen: left, the countdown (large, bold, `monospacedDigit`, `Theme.lime`) above values (headline) and label (secondary); right, a capsule Skip button at least 44 pt tall. Without a rest: "Next" (secondary caption), values, label, no button. `.allDone`: "All sets done". `.noExercises`: the title. The countdown is `Text(timerInterval: rest.interval, countsDown: true)`, which takes all the width it can: give it a leading alignment so it doesn't push Skip away. If `context.isStale`, hide Skip and keep the countdown at 0:00. Dark background (`Theme.background`), white text. `supplementalActivityFamilies([.small])`: for `.small` (Watch, 152 × 69.5 pt on the 40 mm) the same content in compact form, Skip beside the countdown. Dynamic Island: `timer` symbol, countdown, and the expanded view with countdown, next set and Skip. Text is one line with `minimumScaleFactor(0.7)`. VoiceOver: "Skip rest" on the button. Add `#Preview`s for resting, between rests, all done.
- [ ] **Step 6: Run** `xcodegen`, the compile check, a device build (`xcodebuild build -project Workout.xcodeproj -scheme Workout -destination 'generic/platform=iOS' -allowProvisioningUpdates | xcbeautify --quiet`) and the package tests. Expected: all succeed; the built app has `PlugIns/WorkoutWidgets.appex`.
- [ ] **Step 7: Commit** "Slice 7a: Lock Screen card"

### Task 4: Checks and notes

**Files:** Modify `README.md`, `docs/spec.md` §7; Create `docs/slices/slice-7-handoff.md` (Part A)

- [ ] **Step 1:** Add "Manual test — slice 7, Lock Screen timer" to the README, one unticked line for each iPhone check in the spec.
- [ ] **Step 2:** Agree a time with the user, run all UI tests on the iPhone 17e simulator, shut it down. Expected: all 16 pass.
- [ ] **Step 3:** Install on the iPhone 13; the user goes through the README list. Tick only what they confirm. If Skip doesn't work on the Watch, remove it from the `.small` layout.
- [ ] **Step 4:** "As built" note in the spec; Part A of the hand-off, including what the Watch shows during a rest and how it behaves with Apple's Workout app running.
- [ ] **Step 5: Commit** "Slice 7a: README, spec and hand-off"
