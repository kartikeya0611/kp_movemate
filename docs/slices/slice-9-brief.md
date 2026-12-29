# Slice 9 brief: the Plan tab

> **Start from `slice-13-brief.md` (2026-12-29).** The Plan tab is built inside slice 13. The goal, open questions and traps below still count; for the baseline, branch and process, follow the slice 13 brief.

From the coordinator session, 2026-12-26. **Starts after slice 10 (backup) is merged:** read `docs/slices/slice-10-handoff.md` too, and take the test counts from there. You are the worker for this slice. Read this brief, then `CLAUDE.md`, `docs/roadmap.md`, `docs/slices/slice-8-handoff.md` and `App/Plan/PlanHomeView.swift`.

## Goal

The Plan tab should show at a glance what the user has done and what comes next. The user asked for four changes:

1. **Remove the "+" button** (Empty Workout).
2. **Make the Muse button understandable.** The speech bubble isn't clear to them.
3. **Show which days are completed and which workout is next.**
4. **Tapping the week tile opens a calendar**, not just this week.

**The user wants mockups before anything is built.** No app code until they have approved a picture of each changed screen.

## Decided by the user (don't re-open)

- The four changes above.
- UI taste so far: clean screens, nothing that needs explaining, small marks rather than big labelled buttons.

## Decisions the user still has to make (settle them with the mockups; don't assume)

- **What does "completed" mean on a day's card?** Done this week (Monday to Sunday, like the tile's "2 of 5 completed this week"), or done in the current round of the plan, however long it takes?
- **Which day is "next"?** Show the options with a real example. The plan is Pull, Push, Legs, Upper, Delts + Arms. The user does Pull, skips Push and does Legs: is Push next, or Upper? Also settle what is next:
  - on Monday, when last week ended halfway through the plan;
  - when every day is done;
  - with no history at all;
  - after the same day was done twice.
- **What does "next" look like?** For example, a mark on the card, or the cards also opening at that day.
- **The Muse button.** The slice 8 worker suggested the word "Muse". It opens the connection, the last change with Undo, and importing by hand.
- **The calendar.** What does a day with a workout show, and what does tapping it do (recommended: open that workout)? What about two workouts on one day? How far back and forward does it go?

## What exists

- **Baseline (on `3a9204a`):** 845 tests in `Packages/WorkoutCore` and 58 inbox tests pass (run by the coordinator). The slice 8 hand-off reports all 21 UI tests passing; `testRefusedDayNameAsksAgain` fails now and then, and did before slice 8.
- **Plan tab:** `App/Plan/PlanHomeView.swift` has the toolbar, `WeekStripView` (the week tile) and one swipeable `PlanDayCard` per day.
- **Week logic:** WorkoutCore `Display/WeekProgress.swift` and `CalendarWeek.swift`. Weeks start on Monday. A plan day counts once a week; workouts without a plan day tick the date but don't count as a plan day.
- **Finished workouts:** `PlanHomeView` already loads them all. `WorkoutDetailView` shows one, today only from the History tab.
- **Empty Workout:** the "+" calls `WorkoutStarter.start(.empty)` in `App/Plan/WorkoutStarting.swift`, which calls `WorkoutSession.startEmpty`.

## Traps

1. **"+" is the only way to start a workout outside the plan.** Say this to the user once, during the mockups. Workouts without a plan day must still open, finish, and show in History, Progress and the calendar: past ones exist, and imports can bring more.
2. **Clean up what the "+" leaves behind** in the app, but check before removing `startEmpty` from WorkoutCore: many tests use it to set up a workout.
3. **Muse's plans apply by themselves only when nothing is in the way** (`AppState.isQuiet`). A calendar, or a workout opened from it, must count as in the way, and a waiting plan or file must follow when it closes.
4. **"Completed" and "next" depend on `Workout.planDay`.** Deleting a day clears that link. Imported workouts are linked by day name, or not at all. Muse can add, remove, rename or reorder days at any time, and Undo can bring them back. Two days can share a number, so use the app's own order (`PlanImporter.inPlanOrder`).
5. **Deleted items.** A query can still list a workout or day deleted a moment ago, and reading it crashes the app. Filter with `isAlive` first, as the existing views do.
6. **Date changes.** Midnight, a new week, a time-zone change and coming back to the foreground must refresh the marks. `now` in `PlanHomeView` already covers midnight and the foreground.
7. **The button's name.** `UITests/ImportUITests.swift` and `UITests/MuseUITests.swift` find it as "Muse". README says "speech bubble" in several places: update them all.

## Constraints and lessons from earlier slices

- **Rules:** everything in `CLAUDE.md`. Apple frameworks only. Works in airplane mode.
- **"Next" is worked out from the logged workouts,** not stored. No data-model change is expected; if one is needed, ask first.
- **Put the rules for "completed" and "next" in WorkoutCore,** with unit tests, not in the views.
- **Every save and delete stays on the main actor.** The Muse export relies on it.
- **Layouts:** iPhone 13, dark theme, the largest text sizes and VoiceOver. A mark must not rely on colour alone.
- **Work location:** this folder, branch `slice-9-plan-tab`, not a separate worktree.
- **Commits** use the GitHub no-reply address already set for this repo. The repo is public: no secrets, real workouts or real body weight, including in mockups.
- **Simulators:** no need to ask before booting them. Shut them down straight after.
- **iPhone:** install over the existing app with the skill `renewing-the-iphone-app` or the Xcode MCP. **Never delete the app:** it holds the user's real data.
- **Don't change:** the inbox (`inbox/worker.js`), the Watch app, or Watch embedding in `project.yml`.

## Process and skills (use them)

1. `superpowers:brainstorming`, with mockups the user can look at: the Plan tab before, during and after a week, and the calendar. Then the design doc in `docs/superpowers/specs/`.
2. `superpowers:writing-plans`: plan in `docs/superpowers/plans/`.
3. `superpowers:subagent-driven-development`: a reviewer after every task, then a whole-branch review.
4. Project skills: **swiftui-pro**, **swiftdata-pro**, **swift-testing-pro**.
5. Context7 or Apple's documentation for SwiftUI APIs. Don't rely on memory.
6. `superpowers:finishing-a-development-branch`: merge to `main`, and ask before pushing.

No new tool, dependency or account is needed.

## Done means

- The user approved the mockups, and the built screens match them.
- The "+" is gone, and nothing in the app or README still points to it.
- The user can tell what the Muse button is without an explanation.
- The Plan tab shows completed days and the next workout by the rules the user chose. Finishing, editing or deleting a workout updates them.
- Tapping the week tile opens the calendar, and it matches History.
- Unit tests cover "completed" and "next": skipped, repeated and renamed days, removed days, a new week, no history, and workouts without a plan day. Unit and UI tests pass.
- It is installed on the iPhone and the user has looked at it with their real data.
- README has "Manual test — slice 9". `docs/spec.md` §7 says what was built.
- `docs/slices/slice-9-handoff.md` is written.

## Out of scope (don't pull in)

- Cloud backup (slice 10) and the known issues (slice 11).
- Planning workouts on future dates, reminders, and streaks.
- Other changes to the Muse screen, History, Progress or the Watch app.
- Everything else in the roadmap's backlog, unless the user asks.
