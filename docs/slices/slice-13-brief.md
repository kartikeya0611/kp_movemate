# Slice 13 brief: the new look, with the Plan tab and a muscle map

From the coordinator session, 2026-12-29. You are the worker for this slice. **It includes slice 9 (the Plan tab).** Read this brief, then `docs/slices/slice-9-brief.md` (its rules, open questions and traps for the Plan tab all count here, except where this brief says otherwise), `CLAUDE.md`, `docs/roadmap.md`, and the hand-offs of slices 10 and 12.

**Baseline on `f634dbe`:** 1184 package tests and 58 inbox tests pass (run by the coordinator). The slice 12 hand-off reports all 46 UI tests passing. `testRefusedDayNameAsksAgain` fails now and then, and some package tests fail on an overloaded Mac: run them alone.

## Goal

The user finds the app "fine and easy to use" but sees no "wow". It should look like an app people would pay for, and stay as easy as it is.

1. **A new look for the whole iPhone app,** chosen by the user from a few clearly different directions.
2. **The Plan tab** (slice 9): no "+", a Muse button that explains itself, completed days and the next workout, a calendar behind the week tile.
3. **A muscle map:** a body with the muscles trained on a day highlighted, worked out from that day's workouts.

## Decided by the user (don't re-open)

- They like **Hevy's interface**, and have no other look in mind. They want options researched on the web to choose from.
- Mockups are approved before anything is built.
- Clean screens, nothing that needs explaining, small marks rather than big labelled buttons.
- The four Plan tab changes in the slice 9 brief.
- **No manual test sessions.** Test on simulators; the user's normal gym workouts are the final check. Ask for the iPhone only for the install.

## Decisions the user still has to make

Ask them with pictures, a few at a time, with your recommendation first:

- **The direction.** Then its details: colours (is lime kept?), type, cards, how much movement.
- **The Plan tab questions** in the slice 9 brief: what "completed" and "next" mean, the Muse button, the calendar.
- **The muscle map:** where it shows (after finishing, in History, in the calendar, on the Plan tab?), front and back or only what was trained, and whether more sets mean a stronger colour.
- **The Watch app and the app icon:** should they follow the new look? Neither has been asked. The Watch app isn't on the real Watch yet, so the coordinator suggests changing only its colours.

## Steps

**Step 1: directions.** Research on the web how the best workout apps look (Hevy first). Show the user **3 or 4 clearly different directions**, each with the same two screens (Plan tab and a workout in progress) and made-up data. Learn from other apps; don't copy their pictures, icons, texts or exact screens. After the choice, make mockups of every main screen: Plan, day, workout with the rest bar and a cardio countdown, the exercise sheet, History, Progress, calendar, muscle map and the Lock Screen card.

**Step 2: build in parts,** each merged to `main` on its own with all tests passing, so the app is always usable. Suggested:

- **A: the look's foundation and the Plan tab.** Colours, type and shared parts, then the Plan tab with the slice 9 changes. The user sees something new early.
- **B: all other screens.**
- **C: the muscle map.**

## What exists

- **Look:** `App/Theme.swift` holds six colours and the day card gradients; it is also compiled into the Lock Screen card (`Widgets/`). The Watch has its own `Watch/WatchTheme.swift`. The app is dark only and portrait only (`project.yml`).
- **Largest screens:** `App/Workout/ActiveWorkoutView.swift`, `SetRowView.swift`, `ExerciseBlockView.swift`. These are what the user looks at in the gym.
- **Muscles:** `Exercise.primaryMuscles` is free text. The seed plan uses 20 names, plus "cardio": lats, upper back, traps, chest, upper chest, front delts, side delts, rear delts, biceps, triceps, brachioradialis, abs, obliques, quads, hamstrings, glutes, glute medius, adductors, gastrocnemius, soleus. There are no secondary muscles.

## The body drawing

Both of these are under the MIT licence (licence texts read by the coordinator, 2026-12-29):

- **`Jsplice/MuscleMap`:** its licence names the muscle drawings as its own work. It separates muscles finely (for example lats and side shoulder), so it probably fits our names better.
- **`HichamELBSI/react-native-body-highlighter`:** coarser (one area for the whole shoulder, one for the calves).

Take only the shapes, drawn in SwiftUI; **no package**. MIT asks for the copyright line and licence text to be kept: put them in the repo and note the source in `DATA_SOURCES.md`. Don't use the photo-like bodies. Slice 14's animations will use the same figure, so keep the shapes separate from the screen that shows them.

## Traps

All traps in the slice 9 brief, and these:

1. **The "+" is used by tests.** `UITests/CardioUITests.swift` starts its workouts with the "Empty Workout" button. Give those tests another way in before removing it, and don't lose what they check.
2. **UI tests find things by their visible names.** Keep names unless the user chose new ones. Never weaken a test to get it through.
3. **Don't break the gym.** The rest and cardio alerts, the Lock Screen card, ticking, prefill and finishing must work exactly as before. In `Widgets/` change only the look; leave `ActivityCardPresenter`, `RestController` and the alert timing alone.
4. **The Lock Screen card has little room,** and a separate small layout for the Watch (checked at 152 × 69.5 points in slice 12).
5. **Unknown muscle names.** Muse can send any name, exercises added by a history import have none, and "cardio" isn't a muscle. The map needs a mapping from names to areas with a sensible fallback, and must never show a wrong muscle. Put it in WorkoutCore, with unit tests.
6. **Secondary muscles** would need data that doesn't exist yet. They are planned for slice 14; leave room, don't add them.
7. **The backup.** No data-model change is expected. A new stored field would also need `BackupData`, `BackupRestorer` and a new format version: ask first.
8. **`isQuiet`.** Every new sheet or page (calendar, muscle map) must count as "in the way" for Muse's plans, or be closed safely.
9. **Memory and battery.** iPhone 13: no large pictures kept in memory, no animation that runs all the time during a workout. Respect Reduce Motion.
10. **Exercise pictures** come from two sources with different styles. Find a treatment that makes them look like one set. Replacing them belongs to slice 14.

## Constraints

- Everything in `CLAUDE.md`. Apple frameworks only, no paid or bundled fonts, $0, works in airplane mode.
- Largest text sizes, VoiceOver and enough contrast. No meaning by colour alone.
- Work in this folder (`kp_movemate`), branches `slice-13a-…`, `slice-13b-…`, `slice-13c-…`. No other slice is running now; if one starts, the coordinator will say so.
- The repo is public: no secrets, real workouts or real body weight, also in mockups and screenshots.
- Simulators: no need to ask. Shut them down straight after, and stop only those you started.
- iPhone: install over the existing app with the skill `renewing-the-iphone-app`, only from `main` or a branch that contains all of `main`. Make a backup in the app first. **Never delete the app:** it holds the user's real data.
- Don't change `inbox/worker.js`, the plan and history file formats, or Watch embedding in `project.yml`.

## Process and skills (use them)

1. `superpowers:brainstorming` with pictures the user can look at, then the design doc in `docs/superpowers/specs/`.
2. `superpowers:writing-plans`, one plan per part, in `docs/superpowers/plans/`.
3. `superpowers:subagent-driven-development`: a review after every task, then one of the whole branch.
4. Project skills: **swiftui-pro**, **swift-testing-pro**, and **swiftdata-pro** where data is read.
5. Context7 or Apple's documentation for SwiftUI APIs. Don't rely on memory.
6. `superpowers:finishing-a-development-branch` after each part: merge to `main`, and ask before pushing.

No new tool, dependency or account is needed. Ask before adding any.

## Done means

- The user chose the direction and approved the mockups, and the built screens match them (compare simulator pictures side by side).
- Every point under "Done means" in the slice 9 brief that concerns the Plan tab is met.
- Every iPhone screen has the new look, with no old one left over, also Muse, Import, Backup, Welcome and the plan editor.
- The muscle map is right for all 20 names, for unknown names, and for a day with two workouts, with unit tests.
- All package, inbox and UI tests pass.
- It is installed on the iPhone and the user has seen it with their own data.
- README has a short "Manual test — slice 13", written as things to notice during a normal workout. `docs/spec.md` §7 says what was built.
- `docs/slices/slice-13-handoff.md` is written: what shipped, merge commits, rulings, what wasn't checked, new backlog items. The coordinator updates the roadmap.

## Out of scope

- New exercises, exercise animations, secondary muscles and new exercise pictures (slice 14).
- The known issues (slice 11), unless a screen you rebuild makes one disappear. Say so in the hand-off.
- A light theme, streaks, reminders and planning future dates, unless the user asks.
