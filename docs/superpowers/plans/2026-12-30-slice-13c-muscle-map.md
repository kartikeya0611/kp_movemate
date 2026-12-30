# Slice 13 part C: the muscle map, the finish screen and the skill

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A muscle map for this week and the last four, a finish screen where the trained muscles fill up, the Plan animation after it, and a skill for adding exercises.

**Architecture:** All counting and all timing rules live in WorkoutCore with tests, as plain values. The finish screen is a layer over the tabs in `RootView`, fed by a value made after the workout is saved, so nothing about saving depends on it. The Plan animation is remembered only in memory.

**Tech Stack:** Swift 6, SwiftUI, SwiftData, WorkoutCore, Swift Testing, XCTest UI tests, xcodegen.

**Spec:** `docs/superpowers/specs/2026-12-30-slice-13-new-look-design.md` ("Muscle map", "The three animations", "Speed and memory", "Accessibility", "The skill"). Pictures: `screens-4-progress-muscles.png`, `motion-demo.html` in `docs/superpowers/specs/slice-13-mockups/`.

## Global Constraints

Those of the part A and part B plans, with branch `slice-13c-muscle-map` and the full UI test run in Task 6. In addition:

- **The workout is saved first, exactly as today.** The finish screen reads plain values; it never holds a stored model and nothing waits for it.
- Set colours: `#7A3D28` for 1–4 sets a week, `#BC5532` for 5–7, `#FF6A3D` for 8 or more; averages are rounded to the nearest whole number for the step and shown with at most one decimal; above 0 but below 1 counts as the first step. These limits are for looks, not training advice.
- All animations at the demo's half speed. Reduce Motion: colours change without moving. Nothing repeats forever.
- Nothing new is stored on disk and no backup format changes.

## Review Focus

1. **Muse's plan or a file arrives while the finish screen is open:** it waits and follows once the screen closes. (Task 3)
2. **The app is closed or sent to the background during the finish animation:** the workout is already saved; back in the app the screen shows the end state or is gone, and never replays. (Task 3)
3. **A workout with 18 muscles, or only one, or only cardio, or unknown exercises:** filling takes at most 4 s; one muscle looks right; without muscles there is a summary without filling. (Task 1, Task 3)
4. **An exercise deleted from the library after it was trained; a supersets-style workout with the same exercise twice; left and right rows with only one side ticked:** counted by the rules, no crash. (Task 1)
5. **The user taps "Done" or skips at once, or turns the tab while the Plan animation plays:** the final state shows, no half-filled muscle stays. (Task 3, Task 4)

---

### Task 1: Counting sets per part and muscle

**Files:** Create `Body/MuscleSets.swift`, `Body/FinishSummary.swift`, `Body/FillSchedule.swift`; tests for each. Modify `Progress/ProgressReader.swift` (records of one workout, reusing what `lastWorkout` uses).

**Produces:**

```swift
@MainActor public struct MuscleSets {
    public enum Range: Sendable, CaseIterable { case thisWeek, fourWeeks }     // Monday-based; four weeks = this week and the three before
    public struct Row: Identifiable, Hashable, Sendable {
        public var id: Muscle { muscle }
        public let muscle: Muscle; public let sets: Double                      // a week; the average for fourWeeks
        public let parts: [Part]                                                // only when parts differ and there are at least two
        public struct Part: Hashable, Sendable { public let part: BodyPart; public let sets: Double }
    }
    public let perPart: [BodyPart: Double]
    public let rows: [Row]                       // most sets first, ties in the order of Muscle.allCases; none with 0
    public let notTrained: [Muscle]              // trained by the plan, 0 sets in the range, in the order of Muscle.allCases
    public init(range: Range, workouts: [Workout], days: [PlanDay], now: Date, targets: MuscleTargets, calendar: Calendar = .current)
    public static func step(_ sets: Double) -> Int                              // 0 none, 1, 2, 3
}
extension BodyPart { public var shortName: String { get } }                    // "upper", "lower", "long head", "outer" …

public struct FinishSummary: Identifiable, Hashable, Sendable {                 // plain values
    public let id: UUID                          // the workout's
    public let title: String; public let minutes: Int; public let setCount: Int
    public let muscles: [Muscle]                 // in order of first tick; each with its parts below
    public let parts: [Muscle: Set<BodyPart>]
    public let records: [ProgressOverview.NewRecord]
    @MainActor public init(workout: Workout, records: [ProgressOverview.NewRecord], targets: MuscleTargets)
}
public struct FillSchedule: Hashable, Sendable {
    public static let fill = 0.85, gap = 0.65, longest = 4.0
    public init(count: Int)
    public func start(_ index: Int) -> Double    // gap 0.65, closer together when the last would end after 4 s
    public var end: Double { get }               // 0 without muscles
}
```

- **What counts:** ticked rows of finished workouts, no warm-ups, by the workout's start. Rows with the same exercise slot and the same set number (left and right) are one set. A set counts once for each muscle its exercise targets, and once for each part. Cardio and deleted exercises count for none.
- [ ] Failing tests first: one set with several parts of a muscle counts once for the muscle; 4 standing and 4 seated calf raise sets give calves 8, upper 4, lower 4 and step 1 for both parts; left and right are one set, one side alone too; warm-ups; two workouts a day; Sunday night; four-week average with an empty week; steps at 0, 0.25, 1, 4, 4.5, 5, 7, 7.5, 8; not trained lists only the plan's muscles; schedule for 0, 1, 5 and 18 muscles; summary with the same exercise twice, unknown exercises, cardio only.
- [ ] Run (fail), implement, run the package tests (pass). Commit: "Slice 13c: counting sets per muscle and part".

### Task 2: The muscle map

**Files:** Create `App/Muscles/MuscleMapView.swift`, `MuscleMapBody.swift`, `MuscleSetRow.swift`. Modify `App/Body/BodyView.swift` (a colour per part), `PlanRoute.swift`, `PlanHomeView.swift`, `PlanWeekView.swift`, `ProgressRoute.swift`, `ProgressHomeView.swift`, `ProgressOverviewView.swift`. Test: create `UITests/MuscleMapUITests.swift`.

- As in `screens-4-progress-muscles.png` (right): "This week" and "4 weeks" as a segmented control, front and back, the legend "1–4 sets", "5–7", "8 or more", the muscles with their numbers in two columns (one at accessibility sizes) **without colour squares**, "Upper 4, lower 4" below a muscle whose parts differ, then a card "Not trained yet this week" or "Not trained in 4 weeks". Without workouts in the range: the grey body and "Finished workouts appear here."
- Opens as a page from the body on Plan (now a button, hint "Opens the muscle map") and from a "Muscles" row in Progress. On Plan it is a `PlanRoute`, so it counts as "in the way".
- Fetches only the range's workouts; totals are worked out when the page opens, when workouts or the plan change, and at midnight, not per redraw. VoiceOver reads the body as one sentence and each row as "Lats, 10 sets".
- [ ] UI test with `-uiTestManyWorkouts`: Plan → body → map → "4 weeks" → back; Progress → "Muscles" → back. Fails, implement, passes. Also run `PlanWeekUITests`, `ProgressUITests`, `MuseUITests`, `ImportUITests`.
- [ ] Pictures at normal and largest text, this week and four weeks, empty. Commit: "Slice 13c: the muscle map".

### Task 3: The finish screen

**Files:** Create `App/Finish/FinishView.swift`, `FinishBody.swift`, `NewBestsCard.swift`. Modify `App/Workout/AppState.swift`, `App/RootView.swift`, comments in `ActiveWorkoutView.swift` and `PendingWorkoutEnd.swift`. Test: create `UITests/FinishUITests.swift`; change the UI tests that finish a workout.

- `AppState.finished: FinishSummary?`, set in `completePendingEnd` after a successful save, instead of opening History. Discarding sets nothing; a discard that became a finish does. "Finish Pull and start Push" skips it. `closeEverything` clears it, `nothingIsOpen` needs it nil, `openImport` holds a file while it is open, and closing it calls `openPendingImportIfAny` and lets a waiting Muse plan apply.
- **A layer over the tabs in `RootView`**, not another cover, so it is there when the workout screen slides away: background at once, content when `finished` is set. The tabs under it are hidden from touch and VoiceOver. If saving fails, today's alert shows and the layer goes.
- **Order:** the body, front or back, whichever the muscles show more of, or both side by side when both sides have some; each muscle fills from bottom to top by `FillSchedule`, with a light tap (`sensoryFeedback`) and its name; then "Push done", minutes and sets; then, if there are any, "2 new bests" with each exercise, its result and its gain, numbers counting up over 1 s. "Done" (orange) and "See workout" (text) are there from the start of the summary.
- **A tap anywhere skips to the end.** Reduce Motion, VoiceOver, or coming back from the background: the end state at once. Without muscles: no body filling, the summary at once.
- "Done" shows the Plan tab at its top level; "See workout" opens the workout in History, as finishing did until now.
- Drawing: one `TimelineView(.animation)` that stops at the end, with the shapes' paths made once; no work per frame beyond clipping and filling. Check 60 frames a second in the simulator and that nothing runs after the end.
- [ ] UI test: finish → skip by a tap → "Done" → Plan with the tick; finish → "See workout" → the workout in History. Tests that expected History after finishing go through "See workout"; no other check changes. With `-uiTestInMemory` the animation runs as for a user.
- [ ] Run `FinishUITests`, `PlanWeekUITests`, `LoggingUITests`, `CardioUITests`, `ProgressUITests`, `CalendarUITests`, `MuseUITests`, `ImportUITests`. Pictures: during, the end with and without bests, one muscle, a cardio workout, largest text, Reduce Motion. Commit: "Slice 13c: finishing a workout fills the muscles you trained".

### Task 4: Plan after a workout

**Files:** Modify `App/Plan/PlanWeekView.swift`, `App/Body/BodyView.swift`, `App/Workout/AppState.swift`.

- The first time Plan appears after a finish, the muscles that this workout added to the week fill from bottom to top, then the white outline draws itself on the next day's muscles in 1.8 s. Muscles trained earlier in the week are orange from the start. Then the next day's card gets its outline.
- `AppState` holds the parts to fill, in memory only; taken when the animation starts, so it plays once. Another tab, a pushed page or the background ends it in the final state. Also after "Finish Pull and start Push", the next time Plan appears.
- Reduce Motion: the final state, no movement.
- [ ] Implement; compile check; `PlanWeekUITests`, `FinishUITests` pass. Record frames (simulator video or a series of screenshots) and look at the start, middle and end. Commit: "Slice 13c: the Plan tab shows what you just trained and what comes next".

### Task 5: The skill for adding an exercise

**Files:** Create `.claude/skills/adding-an-exercise/SKILL.md` and `scripts/render-target.swift` or a preview recipe that needs no new dependency; modify `CLAUDE.md`, `.claude/skills/README.md`.

- Use superpowers:writing-skills. For "add an exercise" or a new exercise from Muse that isn't in the list: research the main target with a source; decide the parts by the design's rules (only the main target; one part only when studies show it clearly leads or it is the usual gym advice the user chose; mark the basis); add the row to `data/exercise-muscles.json` and to the pinned test; 2 do and 2 avoid tips and a checked video in `data/exercise-guides.json`; render the drawing and look at it; run the package tests; show the user the picture, the words and the basis. Say plainly when studies don't settle it. Slice 14 adds a movement step (`docs/slices/slice-14-movement-notes.md`).
- [ ] Try it once on an exercise that isn't in the app (for example "Bulgarian Split Squat") in a scratch copy, keep nothing of it, and correct the skill where it was unclear.
- [ ] Commit: "Slice 13c: a skill for adding an exercise".

### Task 6: Final checks and documents

**Files:** Modify `README.md`, `docs/spec.md` (section 7), `docs/roadmap.md`, `CLAUDE.md`. Create `docs/slices/slice-13-handoff.md`.

- [ ] Memory with `footprint` against the commit before slice 13, with three years of made-up workouts: Plan, a workout, History, the muscle map, the finish screen. Launch time to the first Plan screen in a release build. Not clearly worse; the drawing is read off the main thread first if it is.
- [ ] Every screen beside its approved picture once more, at normal and largest text, with Reduce Motion on and off.
- [ ] README: one manual test for the whole of slice 13, at most ten things to notice in normal use. Hand-off with counts, numbers, choices made for the user, and what is open.
- [ ] All package, UI and inbox tests and the Watch build pass. Commit: "Slice 13c: documents, measurements and hand-off".

Then a review of the whole branch, fixes, merge to `main`, and the update of the user's iPhone with the project skill `renewing-the-iphone-app` (install over the app, never delete it). No push without asking.
