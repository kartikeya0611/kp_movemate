# Slice 13 part B: every other screen, and the muscle that fills as you tick

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The new look on the workout, exercise, History, Progress, Muse, Import, Backup and setup screens, the Lock Screen card, the Watch and both icons, plus the "each set" animation.

**Architecture:** Screens keep their logic, names and tests; only their drawing changes. Small package helpers give the numbers a drawing needs (share of ticked rows, share of a rest that has passed, best result). Drawings come from part A's store of finished pictures; an animation only fades one stored picture over another.

**Tech Stack:** Swift 6, SwiftUI, SwiftData, WidgetKit/ActivityKit, WorkoutCore, Swift Testing, XCTest UI tests, xcodegen.

**Spec:** `docs/superpowers/specs/2026-12-30-slice-13-new-look-design.md` ("The look", "Other screens", "The three animations" no. 2, "Speed and memory", "Accessibility"). Pictures: `docs/superpowers/specs/slice-13-mockups/`.

## Global Constraints

Those of `docs/superpowers/plans/2026-12-30-slice-13a-look-and-plan.md`, with branch `slice-13b-screens` and the full UI test run in Task 8. In addition:

- **Logging a set must not get slower or harder.** Tap areas stay at least as large as today; typing, focus, scrolling, swipe to delete, saving and the order of exercises don't change.
- **Alerts, countdown logic, notifications, `ActivityCardPresenter`, `RestController`, `CardioController`, the Watch's behaviour and all stored data stay untouched.** `WorkoutCard` gets no new stored field.
- VoiceOver labels, accessibility identifiers and button names stay, unless a task says otherwise.
- Nothing runs continuously during a workout except the countdown that already does.
- The photo (`ExerciseImage`) stays only in the exercise sheet.

## Review Focus

1. **A set is ticked on the Watch while the phone shows another exercise, or the screen is closed:** drawings show the right share when seen again, nothing flashes late. (Task 2)
2. **An exercise is replaced, or its last unticked row is deleted:** the drawing follows, no crash, a flash only when a tick finished it. (Task 2)
3. **−15s or +15s during a rest, a rest that ended while the app was away, and a walk of over an hour:** the filled part is never outside 0 to 1 and never jumps to full and back. (Task 1, Task 3)
4. **An exercise never logged, only done with bodyweight, or cardio:** the sheet shows no "Your best", total reps, or no best at all. (Task 1, Task 4)
5. **An exercise with a long name, notes and no known target at the largest text:** nothing is cut off and the ⋯ menu stays reachable. (Task 2, Task 5)

---

### Task 1: The numbers the drawings need

**Files:** Modify `Display/WorkoutSummary.swift`, `Session/RestTimer.swift`, `Session/CardioCountdown.swift`, `Progress/ProgressReader.swift`. Test: extend the existing test files of each.

**Produces:**

```swift
extension WorkoutSummary {
    /// Ticked rows out of all rows, 0...1. No rows: 0. Deleted rows are skipped. Warm-ups count as rows.
    public static func tickedShare(_ item: WorkoutExercise) -> Double
}
extension RestTimer { public func fractionDone(at date: Date) -> Double }          // 0...1, 1 - fractionLeft
extension CardioCountdown { public func fractionDone(at date: Date) -> Double }    // 0...1
extension ProgressReader {
    /// "24 kg × 10", "BW × 9" or "24 reps", by the rules Progress uses. Nil: never logged, cardio, or no such exercise.
    public static func bestText(exerciseID: UUID, in context: ModelContext) throws -> String?
}
```

- [ ] Write failing tests: share 0, 2 of 4, 4 of 4, no rows, a deleted row; rest and walk at the start, the middle, the end, before the start and long after it, and a rest after +15 and −15 s; best for weight, bodyweight only, never logged, cardio, unfinished workout ignored (as Progress does), unknown id.
- [ ] Run (fail), implement, run the package tests (pass).
- [ ] Commit: "Slice 13b: numbers for the filling drawings".

### Task 2: The workout screen, and the muscle that fills as you tick

**Files:** Modify `App/Workout/ActiveWorkoutView.swift`, `ExerciseBlockView.swift`, `ClosedExerciseRow.swift`, `SetRowView.swift`, `SetColumns.swift`, `WorkoutStatsHeader.swift`, `App/Demo/ExerciseDemoPicture.swift`, `App/Body/ExerciseTargetPicture.swift`. Create `App/Workout/SetProgressPicture.swift`. Test: `UITests/LoggingUITests.swift` stays as it is.

**Produces:** `SetProgressPicture(exercise: Exercise?, share: Double, size: CGFloat, flashes: Bool = false)`.

- As in `screens-1-plan-day-workout.png` (right): stats as label over number; closed rows with the drawing, name, "3/3" and an orange tick; the open exercise as one card with a drawing of about 88 pt, name, target words in `Theme.warm`, sets, reps and rest in secondary text, note and "per side" line as today, a play icon and ⋯; rows separated by hairlines instead of boxes; number fields on `Theme.raised`; round tick buttons, orange when ticked; "Add set".
- **The app's words stay:** "Previous", "Add Set", "Add Exercise". The gain beside the previous value in the picture isn't built (today's app doesn't show it there).
- **Finish** is a bright button (`Theme.bright`, dark text), not orange. "Add Exercise" is a quiet row in `Theme.surface`.
- Warm-up and drop set labels keep their own colours but must differ from the accent: warm-up `Theme.warm`, drop set purple; the letter says it too.
- **SetProgressPicture:** the grey drawing (stored picture without lit parts) under the lit one (stored picture), whose opacity is `share`. A change moves over 0.65 s; under Reduce Motion it changes at once. In edit mode and in closed rows it shows the same share. No target: the equipment icon, no animation. Cardio: its icon; it turns orange when done.
- **The flash:** when a tick (here or on the Watch) completes an exercise, its row's drawing brightens once for about 0.35 s after it has closed. Not when the last unticked row was deleted, not when the screen opens, not under Reduce Motion. `ActiveWorkoutView.progressChanged` knows what was just completed; compare the ticked count to tell a tick from a deletion.
- The whole picture and name stay tappable for the demo, with today's labels and hints; the play icon is part of that button.
- [ ] Implement; compile check. Run `LoggingUITests`, `CardioUITests`, `ExerciseDemoUITests`, `CalendarUITests`, `PlanWeekUITests` (pass).
- [ ] Pictures at normal and largest text: live with 2 of 4 ticked, per side exercise, exercise with a long note, no known target, cardio, edit mode, keyboard open. Compare with the approved picture.
- [ ] Measure: time from tap on a tick to the change on screen, and typing in a field, before (`main`) and after with 12 exercises; no slower. Note the method and numbers.
- [ ] Commit: "Slice 13b: the workout screen, and the muscle that fills with every set".

### Task 3: Rest and walk bars

**Files:** Modify `App/Workout/RestBar.swift`, `CardioBar.swift`. Create `App/Workout/CountdownFill.swift`.

- As in the pictures: a full-width bar at the bottom edge (it fills the safe area), the time large at the left with the words below, buttons at the right. The background fills from left to right as time passes: `#5A2C1E` over `Theme.control`. Rest: "−15s", "Skip" (orange), "+15s". Walk: "Stop" (orange).
- **CountdownFill(share:)** follows the existing half-second tick with a linear animation of the same length, so no new timer runs. A new rest starts at 0 without sliding back.
- Buttons at least 48 pt high and as easy to hit as today: at normal text at least 60 pt wide with 8 pt between. At accessibility sizes the buttons go below the time, across the full width.
- The time reads "Rest 1:24" to VoiceOver and in the `rest-time` identifier's label, as today; on screen the word may move below ("Rest, then set 3" keeps today's `nextLabel` text). Walk likewise; `cardio-time` keeps its label.
- In the last 5 seconds of a rest the time pulses gently (scale up to 1.06, once a second); not under Reduce Motion.
- At zero: today's haptic, one second fully orange with dark text, then it hides. All logic (stale timers, hiding, tasks) stays as it is.
- [ ] Implement; compile check; run `LoggingUITests`, `CardioUITests` (pass). Pictures: rest at the start, half, last seconds, over; walk; over an hour; largest text; with the import banner.
- [ ] Commit: "Slice 13b: rest and walk bars that fill up".

### Task 4: The exercise sheet

**Files:** Modify `App/Demo/ExerciseDemoSheet.swift`, `TipsBox.swift`, `PlayMark.swift`, `DemoVideoView.swift` (look only), callers of `ExerciseGuides.demo(for:)` only if the sheet needs the exercise. Create `App/Demo/TargetCard.swift`.

- Order: photo and name (as today, with "per side"), video, target card, "Do this", "Avoid this", "Find on YouTube". Today the tips come before the video; the design moves the video up. It still loads only when tapped, and is released when the sheet closes.
- **Target card:** a drawing about 150 pt high, "Main target" with the words in `Theme.warm`, "Your best" with `bestText`. Without a target the card shows only the best; without both it is left out. An exercise that trains front and back (Leg Press, Hack Squat) shows both sides here. The muscle names that Muse sent no longer show under the name when we have target words; without words they stay.
- "Do this" ticks are orange circles with dark ticks, "Avoid this" grey circles with a dark minus; titles in white. The words of the tips don't change.
- [ ] Implement; compile check; run `ExerciseDemoUITests` (pass; a test that relies on the old order changes only how it scrolls). Pictures: with and without a guide, per side, both sides, never logged, cardio, largest text.
- [ ] Commit: "Slice 13b: the exercise sheet shows the target and your best".

### Task 5: History and a finished workout

**Files:** Modify `App/History/HistoryCard.swift`, `HistoryList.swift`, `WorkoutDetailView.swift`, `WorkoutTimeEditor.swift`.

- **Cards** as in `screens-3-history-calendar.png` (left): small body at the left (whole figure, `BodyCrop.side`, trained parts), title, date at the right, "58 min · 4,310 kg" below, then every exercise with its best set in a right-hand column. The "MoveMate" tag stays, and every exercise is listed. Month headings ("October", with the year when it isn't the current one) between cards. A cardio-only workout shows its icon.
- `TrainedParts.parts` for a card is worked out once per card, not per redraw while scrolling.
- **Finished workout:** both bodies with the trained muscles at the top, the four values as label over number in two rows of two (at accessibility sizes one below the other), then the exercises with their drawings and rows separated by hairlines. Today's header breaks at the largest text; this fixes it. The ⋯ button is white.
- [ ] Implement; compile check; run `CalendarUITests`, `LoggingUITests`, `ImportUITests` (pass). Pictures with `-uiTestManyWorkouts` at normal and largest text; scroll 60 cards and check nothing is drawn twice.
- [ ] Commit: "Slice 13b: History with the muscles of every workout".

### Task 6: Progress and the Lock Screen card

**Files:** Modify `App/Progress/*` (look only), `Widgets/WorkoutCardView.swift`, `WorkoutWidgets.swift`. (`cardGradient` already went in part A.)

- **Progress** as in `screens-4-progress-muscles.png` (left): surface cards, gains in `Theme.warm`, this week's bar orange and the others grey (`#434E5B`), chart titles inside their cards. Same content and words ("new records" stays). The "Muscles" row comes in part C. Charts and body weight screens get the colours. Chart lines stay distinguishable without colour.
- **Lock Screen card:** the time white and large at the left, the message beside it, "Skip" as an orange button with dark text, and a thin orange line along the bottom that fills by itself: `ProgressView(timerInterval:countsDown: false)` with the linear style, only while a countdown runs. No update may be sent for it. Between countdowns, after them and when stale: no line. Dynamic Island colours follow.
- **The small Watch layout must still fit 152 × 69.5 points** and has no line; only colours change there.
- [ ] Implement; compile check; run `ProgressUITests` (pass). Render every preview of the card, small ones at 152 × 69.5, and look at each.
- [ ] Commit: "Slice 13b: Progress and the Lock Screen card in the new look".

### Task 7: The remaining screens, the Watch and the icons

**Files:** `App/Muse/`, `App/Import/`, `App/Backup/`, `App/Plan/Editor/`, `App/Workout/ExercisePickerSheet.swift`, `App/StoreErrorView.swift`, banners and lines on Plan (look only); `Watch/WatchTheme.swift` and its users; both `AppIcon.appiconset/icon-1024.png`; create `scripts/make-app-icon.swift`.

- Every one of these screens: background `Theme.background`, cards and list rows `Theme.surface`, separators and secondary text as in the table, one orange main button at most, errors as today. Content, words and order unchanged. Exercise rows in the editor, the picker and the import preview get `ExerciseTargetPicture`; after this `ExerciseImage` is used only by the exercise sheet.
- **Watch:** `WatchTheme.lime` becomes `accent` (#FF6A3D) with `onAccent` (#1A0700) for text on it. `RestEdgeLine` turned orange for the last seconds; it now turns white, because the line itself is orange. Nothing else changes on the Watch.
- **Icons:** the same dumbbell, `#1A0700` on `#FF6A3D`, drawn by the script at 1024 × 1024 without transparency, for both apps.
- [ ] Implement; compile check; Watch build. Run `MuseUITests`, `ImportUITests`, `BackupUITests`, `RestoreUITests`, `PlanEditorUITests` (pass). Pictures of every screen at normal and largest text (previews where a screen is hard to reach), and three Watch screens (set, rest, last seconds).
- [ ] Commit: "Slice 13b: the remaining screens, the Watch and the icons".

### Task 8: Measurements, documents and the last checks

**Files:** Modify `README.md`, `docs/spec.md` (section 7), `docs/roadmap.md`. Create `docs/slices/slice-13b-handoff.md`.

- [ ] Memory with `footprint` on the simulator, `-uiTestInMemory -uiTestManyWorkouts`, against `main`: a workout with 12 exercises, History scrolled 60 cards, Progress, the exercise sheet before a video. Not clearly higher (more than 10 MB).
- [ ] A grep for leftovers: `lime`, `cardGradient`, unused files, system blue, white text on orange.
- [ ] README: manual test for part B, at most eight things to notice in a normal gym workout. Hand-off with counts, numbers and what is open.
- [ ] All package tests, all UI tests, the inbox tests and the Watch build pass.
- [ ] Commit: "Slice 13b: documents, measurements and hand-off".

Then a review of the whole branch, fixes, and merge to `main`; no push without asking.
