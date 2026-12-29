# Slice 12: Gym Fixes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** One notice when a rest ends, a countdown for cardio with one notice at its end, and the best Watch settings in the README.

**Architecture:** When a countdown starts, the app hands iOS two Live Activities: the countdown, already ended with `.after(end)`, and a "Rest over" / "Walk done" card scheduled for the end with its own alert ("the pair"). WorkoutCore decides when to use the pair and moves the alert between the notification and the card, notification first, so an alert is never missing. The cardio countdown is a separate value and controller beside the rest.

**Tech Stack:** Swift 6, SwiftUI, SwiftData, ActivityKit, WidgetKit, UserNotifications, Swift Testing, XCTest, xcodegen.

**Spec:** `docs/superpowers/specs/2026-12-29-slice-12-gym-fixes-design.md`

## Global Constraints

- **Work only in `/Users/coditas/Desktop/kp_projects/kp_movemate-slice-12`, branch `slice-12-gym-fixes`.** Never touch the sibling folder `kp_movemate`. Check every absolute path, including XcodeBuildMCP's project path. Never use bare `git stash`. Never push.
- Simulator: **iPhone 17** (`305EB379-C3D4-4B81-BBB3-D2138818B4EB`) only; iPhone 17e belongs to another session. Shut it down after use if you booted it. Never install anything on the real iPhone.
- $0, Apple frameworks only, works in airplane mode. **No data-model change.** `RestTimer`, the saved `restTimer` key, `WorkoutSnapshot`, `WatchPayload`, the backup and Muse's export don't change. No Watch app code changes. Don't touch `inbox/` or Watch embedding in `project.yml`.
- Edit `project.yml`, never `.pbxproj`; run `xcodegen` after adding a file.
- Keep changes small in `WorkoutApp.swift`, `RootView.swift`, `AppState.swift`, `README.md`, `docs/spec.md`.
- Every save and delete stays on the main actor. UI tests (`-uiTestInMemory`) never create a card or a real notification.
- An alert may come twice after a crash, but never not at all while a countdown runs. No alert after Skip, finish or discard.
- Skip is the card's only button; a cardio card has none. Texts exactly: "Rest over", "Walk done" / "Cardio done", "Start 15 min", "Stop", "Log 11 min", "Keep walking" / "Keep going", "Cancel the timer", "Log 15 min and finish", "Finish without the walk" / "Finish without the cardio", "Keep going".
- The repo is public: made-up numbers only in tests and previews. Never commit `Local.xcconfig`, a Team ID, `data/seed/history.json` or `data/exercise-images/*.jpg`.
- Compile check: `set -o pipefail; xcodebuild build-for-testing -project Workout.xcodeproj -scheme Workout -destination 'generic/platform=iOS Simulator' | xcbeautify --quiet` (succeeds, no new warnings).
- Package tests (845 at the start): `cd Packages/WorkoutCore && swift build --build-tests && (swift test --skip-build --skip MuseExportTests & swift test --skip-build --filter MuseExportTests & wait)`. Both halves must pass.
- Check Apple APIs with the Xcode MCP's `DocumentationSearch`. Skills: swift-testing-pro, swift-concurrency-pro, swiftui-pro.
- Commit messages end with `Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>`.

## Review Focus

1. **The next set's weight is corrected while a rest runs:** the pair is replaced with the same end, the new numbers show at zero, still one alert. (Task 3)
2. **A walk is finished the next morning:** "Log … and finish" ticks the row at the walk's own end, so the workout doesn't last all night. (Task 6)
3. **The user walks on, types 20 over 15 after the end, then taps Finish:** the question offers 20, not 15. (Task 1, Task 6)
4. **The walk's row is deleted, or ticked on the Watch, during the countdown:** the countdown and its alert go. (Task 1)
5. **The app is opened again in the last seconds of a rest, or just after it:** the pair is kept, not rebuilt; no second alert. (Task 3)

## File Structure

| File | Responsibility |
|---|---|
| `Packages/WorkoutCore/Sources/WorkoutCore/Session/CardioCountdown.swift` | The walk's countdown: dates, words, minutes to log |
| `…/Session/CardioController.swift` | Starts, stops, restores and settles it |
| `…/Session/EndAnnouncing.swift` | How the card takes over an end alert and gives it back |
| `…/Session/RestController.swift`, `RestNotifying.swift` | Remember the ended rest; notification title |
| `…/Card/WorkoutCard.swift`, `WorkoutCardShowing.swift`, `WorkoutCardController.swift` | Card states; the pair; when to use it |
| `App/Card/ActivityCardPresenter.swift`, `Shared/WorkoutCardAttributes.swift` | The pair in ActivityKit |
| `Widgets/WorkoutCardView.swift`, `WorkoutWidgets.swift` | Drawing the new states |
| `App/Workout/CardioBar.swift`, `StartCardioButton.swift`, `CardioQuestion.swift` | The walk's bar, button, and the Stop / Finish questions |

---

### Task 1: The cardio countdown (WorkoutCore)

**Files:** Create `Session/CardioCountdown.swift`, `Session/CardioController.swift`. Modify `Session/RestNotifying.swift`, `Session/RestController.swift`, `Session/WorkoutSession.swift`, `App/Workout/RestNotifications.swift`. Tests: create `CardioCountdownTests.swift`, `CardioControllerTests.swift`; adapt the two notification fakes.

**Interfaces — Produces:**

```swift
public struct CardioCountdown: Codable, Equatable, Sendable {
    public let setID: UUID, startedAt: Date, minutes: Double, exerciseName: String
    public var endsAt: Date
    public static let longestMinutes = 240.0
    public static func canStart(minutes: Double?) -> Bool          // > 0 and <= 240
    public func remaining(at: Date) -> TimeInterval                // never below 0
    public func isFinished(at: Date) -> Bool
    public func minutesDone(at: Date) -> Double?                   // nil under 30 s
    public var word: String                                        // "Walk" or "Cardio"
    public var doneTitle: String                                   // "Walk done"
    public var keepGoingTitle: String                              // "Keep walking" or "Keep going"
    public var finishWithoutTitle: String                          // "Finish without the walk"
    public var alertBody: String                                   // "15 min · Treadmill Walk"
}

@Observable @MainActor public final class CardioController {
    public init(defaults: UserDefaults = .standard, notifications: any RestNotifying, rest: RestController)
    public private(set) var countdown: CardioCountdown?            // may have run out and not been cleared yet
    public private(set) var ended: CardioCountdown?                // ran out; its row isn't ticked yet
    public func isRunning(at: Date) -> Bool
    public func start(_ set: WorkoutSet, at: Date)                 // no-op unless canStart(set.durationMinutes)
    public func stop()                                             // silent; forgets countdown and ended
    public func clearEnded(at: Date)                               // countdown -> ended, notification left alone
    public func restore(at: Date)
    public func follow(_ context: ModelContext)                    // settles now and after every save
    public func unlogged(in workout: Workout) -> CardioCountdown?  // running or ended, row unticked, in this workout
    public func minutesToLog(for set: WorkoutSet, at: Date) -> Double?
    public func addChangeListener(_ listener: @escaping () -> Void)
}
extension WorkoutSession {
    public static func tickCardio(_ set: WorkoutSet, minutes: Double, at: Date, in: ModelContext) throws
}
// RestNotifying: schedule(after interval: TimeInterval, title: String, body: String)
// SystemRestNotifications: init(identifier: String)   // "rest" and "cardio"
```

Decisions: saved under `cardioCountdown` and `endedCardio`. `word` is "Walk" when the name contains "walk" in any case. `minutesDone` is the elapsed time rounded to the nearest whole minute, capped at `minutes`; from the end on it is exactly `minutes`. `minutesToLog` is `minutesDone` while running; after the end it is the row's own `durationMinutes`, or `minutes` if that is empty. `start` calls `rest.skip()` first. Settling ends the countdown silently when its set can't be fetched, is ticked, or its workout is finished. `RestController.start` is unchanged; the caller asks `isRunning` first (Task 5).

- [ ] **Step 1: Write `CardioCountdownTests`**, countdown of 15 min for "Treadmill Walk" started at `t`:

```swift
#expect(c.endsAt == t + 900)
#expect(c.minutesDone(at: t + 29) == nil)
#expect(c.minutesDone(at: t + 30) == 1)
#expect(c.minutesDone(at: t + 640) == 11)      // 10:40
#expect(c.minutesDone(at: t + 899) == 15)
#expect(c.minutesDone(at: t + 5000) == 15)
#expect(half.minutesDone(at: t + 449) == 7)    // 7.5 min, 7:29
#expect(half.minutesDone(at: t + 450) == 7.5)
#expect(tiny.minutesDone(at: t + 3) == 0.05)   // 0.05 min, run out
#expect(c.doneTitle == "Walk done" && c.alertBody == "15 min · Treadmill Walk")
#expect(bike.doneTitle == "Cardio done" && bike.keepGoingTitle == "Keep going" && bike.finishWithoutTitle == "Finish without the cardio")
#expect(!CardioCountdown.canStart(minutes: nil) && !CardioCountdown.canStart(minutes: 0) && !CardioCountdown.canStart(minutes: 241))
#expect(CardioCountdown.canStart(minutes: 240))
```

- [ ] **Step 2: Write `CardioControllerTests`** (in-memory store and defaults, recording notifications). One test per line:
  - start schedules one notification at the end with title "Walk done" and body "15 min · Treadmill Walk"
  - start ends a running rest and cancels its notification
  - stop cancels and forgets; a second controller on the same defaults restores nothing
  - a running countdown is restored with the same `endsAt`; one that ran out while closed is restored as `ended`
  - `clearEnded` moves it to `ended` without cancelling
  - after a save: row ticked, row deleted, exercise removed, exercise replaced, workout finished, workout discarded → `countdown` and `ended` nil, notification cancelled (parameterized)
  - a save that changes only speed leaves the countdown alone
  - `minutesToLog`: 11 at 10:40; after the end 15; after the end with 20 typed in the row 20
  - `unlogged(in:)` is nil after stop, after the tick, and for another workout
  - `tickCardio(set, minutes: 11, at: d)` stores 11, `completedAt == d`, and starts nothing
- [ ] **Step 3: Run** `swift test --filter Cardio`. Expected: FAIL to compile.
- [ ] **Step 4: Implement.** In `SystemRestNotifications` replace the static identifier and the fixed title; `AppState` passes `identifier: "rest"`. RestController passes the title "Rest over".
- [ ] **Step 5: Run** the package tests and the compile check. Expected: PASS.
- [ ] **Step 6: Commit** `Cardio countdown: dates, minutes to log, and its controller`

### Task 2: What the card says, and who announces

**Files:** Create `Session/EndAnnouncing.swift`. Modify `Card/WorkoutCard.swift`, `Card/WorkoutCardController.swift`, `Session/RestController.swift`, `Session/CardioController.swift`, `App/WorkoutApp.swift`, `App/Workout/AppState.swift`. Tests: `WorkoutCardTests`, `RestControllerTests`, `CardioControllerTests`, `WorkoutCardControllerTests`.

**Interfaces — Consumes:** Task 1. **Produces:**

```swift
// WorkoutCard: the new fields are optional, so a card made by the old version still decodes.
public let rest: Rest?            // the dates of whatever is counting
public let isCardio: Bool?
public let heading: String?       // "Rest over", "Walk done"; nil otherwise
public var canSkip: Bool          // rest != nil && isCardio != true
public init(message: Message, rest: Rest?, isCardio: Bool? = nil, heading: String? = nil)
public init(workout: WorkoutSnapshot.Info, rest: RestTimer?, cardio: CardioCountdown?, now: Date)  // either may have run out

@MainActor public protocol EndAnnouncing: AnyObject {
    var phoneAnnouncesAt: Date? { get }  // nil if nothing runs or the Watch announces
    var alertTitle: String { get }
    var alertBody: String { get }
    func cardTookOver()                  // cancels the notification
    func cardGaveBack()                  // schedules it again if phoneAnnouncesAt is set
}
// RestController and CardioController conform.
extension RestController { public var latest: RestTimer? }       // the running rest, or the last one that ran out
extension CardioController { public var latest: CardioCountdown? }
// WorkoutCardController.init(context:rest:cardio:presenter:wait:)
```

Decisions:
- `cardTookOver` / `cardGaveBack` do nothing when already in that state; after `restore()` the state is unknown, so the first call always acts. Any change of the countdown puts it back to "notification".
- RestController saves the last rest that ran out under `endedRest`: set by `clearEnded()` and by `restore()` when the saved rest is over; removed by `start`, `replace` and `skip`.
- Which state wins: running cardio, then running rest, then whichever ended last, then plain "Next".
- "Rest over" shows only while the workout's latest tick is the rest's own `setID`. "Walk done" shows only while its row exists and is unticked.
- Running cardio: `.next(values: "Treadmill Walk", label: "15 min · 5.5 km/h · 2%")`; missing speed or incline is left out. "Walk done": `.next(values: "15 min", label: "Treadmill Walk")`. "Rest over" keeps the normal message, including `.allDone`.
- `AppState` gets `let cardio`. `WorkoutApp.init` restores it next to the rest and calls `follow` in every mode, UI tests too.

- [ ] **Step 1: Write the card tests:** rest running, rest over, rest over then its set unticked, rest over then a drop set ticked (plain), rest over with all done, cardio running, cardio without speed and incline, walk done, walk done and ticked, rest over later than an unticked finished walk (rest wins), cardio and rest both running (cardio wins), and `JSONDecoder` reading `{"message":…,"rest":…}` made by encoding only the two old fields.
- [ ] **Step 2: Write the announcing tests** for both controllers: took over → nothing pending; gave back → pending at the end; gave back twice → scheduled once; gave back after skip → nothing; a Watch-owned rest → `phoneAnnouncesAt == nil`; `adjust` after took over → pending at the new end; after `restore`, the first `cardGaveBack` schedules.
- [ ] **Step 3: Run** `swift test --filter "WorkoutCard|RestController|Cardio"`. Expected: FAIL to compile.
- [ ] **Step 4: Implement,** still with one card. The controller listens to both countdowns, and its planned refresh waits for the earlier running end.
- [ ] **Step 5: Run** the package tests and the compile check. Expected: PASS.
- [ ] **Step 6: Commit** `The card knows walks, "Rest over" and "Walk done"`

### Task 3: When to use the pair

**Files:** Modify `Card/WorkoutCardShowing.swift`, `Card/WorkoutCardController.swift`, `App/Card/ActivityCardPresenter.swift` (stub only). Test: `WorkoutCardControllerTests`.

**Interfaces — Produces:**

```swift
public struct CardPair: Equatable, Sendable {
    public let counting: WorkoutCard, after: WorkoutCard, endsAt: Date
    public let alertTitle: String, alertBody: String
}
public struct ShownWorkoutCard {        // existing, extended
    public let workoutID: UUID
    public let card: WorkoutCard        // the counting card of a pair, before its end
    public let pair: CardPair?          // nil for one normal card
    public let isCountingVisible: Bool  // false after the counting card was swiped away
}
// WorkoutCardShowing gains:
/// On a throw, the cards on screen are as they were.
func startPair(_ pair: CardPair, workoutID: UUID) throws
```

**The rule in `refresh(now:)`** (`end` = the announcing countdown's `phoneAnnouncesAt`):

1. A shown pair whose `endsAt <= now` counts as one normal card showing `after`.
2. If `end` is set, the wanted pair is (card now, card at `end`, `end`, texts).
   - It is already shown and its counting card is visible: `cardTookOver()`, done. Not visible: rebuild if a start is possible, otherwise `cardTookOver()`.
   - A start is possible (allowed, in the foreground, no failed start since the app became active) and `end - now >= 5`: `cardGaveBack()`, `startPair`, `cardTookOver()`. On a throw: log, remember the failure, go on with 3.
3. Otherwise `cardGaveBack()`, then one normal card: `update` if a normal card of this workout is shown; if a pair is shown, `endAll()` and `start` if possible.
4. **Exception:** a shown pair with the wanted `endsAt` stays when the phone no longer announces (the Watch came into reach).
5. `skipRest()` may start a card although the app is in the background.

- [ ] **Step 1: Make the test fakes share one log** (`presenter.startPair`, `notify`, `cancel`, `endAll`, …) so order can be asserted, and add a helper `alerts(at:)` that counts the pending notification plus a shown pair that hasn't ended.
- [ ] **Step 2: Write the tests.** After every one, `alerts == 1` while a phone countdown runs and `0` otherwise; replay the log and check it is never 0 while one runs:
  - tick in the foreground → `notify, startPair, cancel`
  - +15, −15, next set edited, another set ticked → `notify` comes before the new `startPair`
  - 4 s left → notification only; `isAllowed == false`; `startPair` throws; in the background → one card or none, plus the notification
  - background change of a shown pair (Watch +15) → `notify` before `endAll`, and no start
  - app becomes active mid-rest after a background start → upgraded to a pair
  - `skipRest()` in the background → one plain "Next" card, no alert
  - at the end: `after` equals the wanted card, so no call; then a corrected weight → `update` with the heading kept
  - relaunch: matching pair kept with no start; other end or other set → `notify`, then rebuilt; rest over → nothing rebuilt
  - counting card swiped away: foreground → rebuilt; background → kept
  - the scheduled card disappears (`shown == nil` after `cardWasDismissed`) → notification back
  - a rest the Watch announces → one card, no notification; the Watch comes into reach mid-pair → pair kept
  - a walk → pair with "Walk done"; finishing and discarding during a walk or a rest → `endAll`, 0 alerts
- [ ] **Step 3: Run** `swift test --filter WorkoutCardController`. Expected: FAIL to compile.
- [ ] **Step 4: Implement.** `ActivityCardPresenter.startPair` throws a private `NotBuiltYet` error, so the app keeps working with the notification until Task 4.
- [ ] **Step 5: Run** the package tests and the compile check. Expected: PASS.
- [ ] **Step 6: Commit** `Use a scheduled card for the end of a countdown, notification first`

### Task 4: The pair in ActivityKit

**Files:** Modify `App/Card/ActivityCardPresenter.swift`, `Shared/WorkoutCardAttributes.swift`.

**Interfaces — Consumes:** Task 3. **Produces:** `WorkoutCardAttributes` gains `var pair: PairPart?`, with `struct PairPart: Codable, Hashable { let isCounting: Bool; let endsAt: Date; let alertTitle: String; let alertBody: String }` (optional, so an old card still decodes).

Decisions, all proven in the trial:
- Order in `startPair`: request the scheduled card (`request(attributes:content:pushType:style:alertConfiguration:start:)`, `.standard`, sound `.default`), request the counting card (`staleDate: endsAt`), then send `counting.end(content, dismissalPolicy: .after(endsAt))`, then end all other cards with `.immediate`. If the second request throws, end the scheduled card and rethrow; older cards stay.
- `shown`: a pair is there while its scheduled card is `.pending`, `.active` or `.stale`. Once that card is `.active`, or `endsAt` has passed, it becomes `current` and takes `update` like any normal card.
- A counting card dismissed more than 1 s before `endsAt` was swiped away: `isCountingVisible = false`, then `onDismissed`. Later than that it was the system: ignore it.
- A scheduled card dismissed while it is still ours: forget the pair, then `onDismissed`.
- Launch: find a pair by its attributes (same workout and `endsAt`; counting `.ended`, scheduled `.pending`/`.active`) and take it over. `endSurplusCards` leaves both alone and also ends `.pending` leftovers. `endAll` ends every card in every state.

- [ ] **Step 1: Implement,** replacing the stub. Check each ActivityKit call with `DocumentationSearch`.
- [ ] **Step 2: Compile check.** Expected: PASS, no new warnings.
- [ ] **Step 3: Run on the iPhone 17 simulator** (real store there, made-up workout). Take a screenshot of each: resting and locked; at zero; force-quit mid-rest, then zero; relaunch mid-rest; +15; finish during a rest (no card, no alert). Expected: one notice each time. Save the pictures in the scratchpad, not the repo.
- [ ] **Step 4: Commit** `Swap the card when a rest ends (ActivityKit)`

### Task 5: Start, watch and stop a walk

**Files:** Create `App/Workout/StartCardioButton.swift`, `App/Workout/CardioBar.swift`, `App/Workout/CardioQuestion.swift`. Modify `ExerciseBlockView.swift`, `SetRowView.swift`, `ActiveWorkoutView.swift`, `AppState.swift`. Test: create `UITests/CardioUITests.swift`.

**Interfaces — Consumes:** Task 1. **Produces:**

```swift
struct CardioQuestion: Equatable { enum Reason { case stop, finish }; let reason: Reason; let countdown: CardioCountdown; let minutes: Double? }
// AppState: var cardioQuestion: CardioQuestion?
// View modifier: func cardioStopQuestion() -> some View   (on ActiveWorkoutView)
```

Decisions:
- **Button:** below the first unticked row of a cardio exercise, live mode only, hidden while a countdown runs. Lime "▶ Start 15 min" (`play.fill`), at least 48 pt high, `Theme.control` background, identifier `start-cardio`. Without valid minutes: "Start", disabled. It takes the row's current value and drops keyboard focus first.
- **Bar:** takes RestBar's place while `cardio.countdown != nil`, same style. "Walk 12:31" (`cardio-time`), "Treadmill Walk · 5.5 km/h" in small text, one "Stop" button (`cardio-stop`). At the end it turns lime for 1 s with "Walk done" and the success haptic, then calls `clearEnded`. A countdown that ran out more than 2 s ago is cleared without the flash. Times of an hour or more show as h:mm:ss.
- **Question:** opened by Stop, and by ticking the counting row. Title "Stop the walk?" / "Stop the cardio?". Buttons "Log 11 min" (missing under 30 s), "Keep walking", "Cancel the timer". The minutes are fixed when it opens. It closes by itself when the countdown ends.
- "Log" calls `WorkoutSession.tickCardio`, then `cardio.stop()`.
- The minutes box of the counting row is disabled. A tick on another row during a walk doesn't call `rest.start`.
- `ActiveWorkoutView.end(_:)`, `finishAndStart` and `discardAndStart` call `cardio.stop()` next to `rest.skip()`.

- [ ] **Step 1: Write the UI tests** (add "Treadmill Walk" to an empty workout; use its real name in `plan.json`): start and see `cardio-time`; Stop → "Cancel the timer" → row unticked, minutes unchanged; tick during the walk → the question appears, "Keep walking" keeps `cardio-time`; 0.05 min runs out → "Walk done" shows, the bar goes, the row is unticked and can be ticked. (Under 30 s "Log" must be missing: assert it.)
- [ ] **Step 2: Run them** on iPhone 17 (`-only-testing:WorkoutUITests/CardioUITests`; take the target name from `project.yml`). Expected: FAIL.
- [ ] **Step 3: Implement.** `#Preview` for the button and the bar.
- [ ] **Step 4: Run** `xcodegen`, the UI tests above and `LoggingUITests`. Expected: PASS. Look at a screenshot of the row, the bar and the question.
- [ ] **Step 5: Commit** `Start a cardio countdown from the row, and stop it honestly`

### Task 6: Finish asks about an unticked walk

**Files:** Modify `App/Workout/CardioQuestion.swift`, `ActiveWorkoutView.swift`, `App/Plan/WorkoutStarting.swift`, `Session/CardioController.swift`. Tests: `CardioControllerTests`, `CardioUITests`.

**Interfaces — Produces:** `CardioController.logUnlogged(in workout: Workout, minutes: Double, at now: Date, context: ModelContext) throws`: ticks the row with `minutes` at `min(now, endsAt)`, then `stop()`.

Decisions: `askToFinish` checks `cardio.unlogged(in:)` before `hasTickedSet`. Title "Your walk isn't logged yet" / "Your cardio isn't logged yet". Buttons "Log 15 min and finish" (minutes from `minutesToLog`, missing when nil), "Finish without the walk", "Keep going". "Log … and finish" finishes at once, but if other rows are unticked the normal finish question follows. "Finish without the walk" goes on with the normal flow, including "Nothing logged yet", and the countdown stops only when the workout really ends. "Finish … and start …" asks the same question first, then finishes and starts.

- [ ] **Step 1: Write the unit test:** a walk that ended yesterday at 20:15, logged and finished today at 09:00 → `completedAt` and `finishedAt` are yesterday 20:15.
- [ ] **Step 2: Write the UI tests:** 0.05 min walk run out → Finish → "Log 0.05 min and finish" → History shows the workout; a running walk → Finish → "Keep going" → `cardio-time` still there; "Finish without the walk" with nothing else ticked → "Nothing logged yet".
- [ ] **Step 3: Run.** Expected: FAIL.
- [ ] **Step 4: Implement.**
- [ ] **Step 5: Run** the package tests and `CardioUITests`. Expected: PASS.
- [ ] **Step 6: Commit** `Finish asks about a walk that isn't logged`

### Task 7: Draw the new card states

**Files:** Modify `Widgets/WorkoutCardView.swift`, `Widgets/WorkoutWidgets.swift`.

**Interfaces — Consumes:** `heading`, `isCardio`, `canSkip` from Task 2.

Decisions: `heading` replaces the grey "Next" line, in lime and bold: 23 pt on the Lock Screen (scaling with text size like the rest), 15 pt on the Watch. Skip is drawn only if `canSkip` and not stale. The Watch card must fit 152 × 69.5 points with "Rest over" and with "14:32" fully readable.

- [ ] **Step 1: Implement** and add previews: "Rest over", "Rest over, all done", "Walking", "Walk done", each also `.small`-sized, with 14:32 and 1:02:10 left.
- [ ] **Step 2: Render** every preview with the Xcode MCP's `RenderPreview` and look at each. Expected: nothing cut off or "…" at the default text size.
- [ ] **Step 3: Compile check, then commit** `Card: "Rest over", walking and "Walk done"`

### Task 8: Whole-app check and documents

**Files:** Modify `README.md`, `docs/spec.md` (§7). Create `docs/slices/slice-12-handoff.md`. Not `docs/roadmap.md`.

- [ ] **Step 1: Run everything:** package tests, `node --test "inbox/*.test.js"` (58), all UI tests on iPhone 17. A failed paste test may be the other session's clipboard: run it again first.
- [ ] **Step 2: On the simulator,** walk through a rest and a 1-minute walk, locked, with a force-quit in each, then finish during each. Check that a rest ticked on the paired Watch simulator alerts once, as far as the simulator allows (see `slice-4-handoff.md`); say in the hand-off what couldn't be shown.
- [ ] **Step 3: README:** "Manual test — slice 12" as a short list to notice during a normal workout; correct the slice 7 list (no second notification); the best Live Activity settings for the Watch, from Apple's support pages, step by step, with what stays as it is and that it wasn't compared on the real Watch; one line that a Focus silences the alert.
- [ ] **Step 4: `docs/spec.md` §7 and the hand-off:** what was built, test counts, trial results, known limits (background changes from our Watch app; Focus), and what is left: merge slice 10's `main`, rerun, install on the iPhone with the user's OK.
- [ ] **Step 5: Shut down the simulator and commit** `Slice 12: README, spec and hand-off`
