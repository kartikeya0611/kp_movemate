# Slice 7 brief: Lock Screen timer, then Progress

From the coordinator session, 2026-12-25. You are the worker for this slice. Read this brief, then `CLAUDE.md`, `docs/roadmap.md`, `docs/spec.md` (§2, §3, §4 items 5 and 8, §7, §8) and `docs/slices/slice-5-handoff.md`.

Slice 6 (Apple Health) was dropped for now by the user, so slice 7 follows slice 5.

## Goal

Two parts, built and merged one after the other, each on its own branch:

- **Part A, Lock Screen rest timer** (`slice-7a-lock-screen-timer`). With the phone locked, the user sees the rest counting down and what comes next, without opening the app. They missed this when testing slice 4.
- **Part B, Progress** (`slice-7b-progress`). The Progress tab, now a placeholder, shows whether the user is getting stronger: top set per exercise over time, sessions per week and personal records. It also covers body metrics.

A comes first: it is smaller, and the user has asked for it twice. Part A must run on the iPhone before Part B starts.

## Decided by the user (don't re-open)

- The Lock Screen countdown is a Live Activity, in this slice.
- The phone must auto-lock during a workout. No keep-awake.
- The device a set is ticked on owns the rest alert; Watch ticks always buzz the wrist.
- Progress follows MoveMate's style (spec §4 item 8).
- No Apple Health in this slice, not even for body weight.
- They approve a mockup before UI is built, and prefer small, quiet controls (they turned down a large labelled button in slice 5).

## Blockers and inputs

- **Ask the user for screenshots of MoveMate's progress screens** before designing Part B. There are none in the repo. If they have none, work from mockups. Keep any screenshot out of git: the repo is public.
- **Free account, Part A.** A Live Activity needs a widget extension, which is a new target with its own bundle ID. It should sign with the free team, because no push notifications or App Group are needed, but this is **not proven**. Prove it first: put a bare extension with a hard-coded Live Activity on the iPhone before designing further. If signing fails, stop and tell the user.
- **The real Watch still isn't registered** (see the roadmap). It doesn't block this slice.

## What exists

- **Baseline (on `cfbe475`):** `swift test` in `Packages/WorkoutCore` passes, 528 tests. The slice 5 hand-off lists the UI test runs.
- **Rest:** `RestController` (WorkoutCore) holds the one running `RestTimer`: start, ±15, skip, clear, and restore after a relaunch. `onChange` runs after every change except `restore()`, but it is a single closure already used by `WatchLink`. `App/Workout/RestNotifications.swift` sends "Rest over"; `App/Workout/RestBar.swift` draws the bar.
- **Watch ticks** can wake the phone app in the background and start a rest there (`App/Watch/WatchLink.swift`).
- **Progress tab:** `PlaceholderTab` in `App/RootView.swift`.
- **Body metrics:** `BodyMetric` (date, weight in kg, optional waist in cm) is already in the stored data and nothing uses it. **No data-model change is expected**; if one turns out to be needed, ask first.
- **Display helpers:** `Display/WeekProgress.swift`, `CalendarWeek.swift` and `WorkoutSummary.swift` in WorkoutCore. Check them before writing new week or summary logic.
- No extension target and no Swift Charts code exist yet.

## Part A: facts from Apple's docs (read 2026-12-25)

- A Live Activity can only be **started while the app is in the foreground**, or from a `LiveActivityIntent`. It can be **updated or ended in the background**. So a rest started by a Watch tick with the phone locked can't start one, but it can update one that is already there. Starting it with the workout, instead of with each rest, avoids the problem.
- The countdown can run by itself (`Text(timerInterval:countsDown:)`), with no app running. When it reaches zero the app is usually suspended and can't change the text. `staleDate` and `isStale` are the way to switch to a "Rest over" look; test this on the locked phone.
- A button that uses `LiveActivityIntent` runs in the app's own process, so it can call `RestController`.
- The system ends a Live Activity after 8 hours. After a crash or force-quit, clear leftovers at the next launch (`Activity.activities`).
- The iPhone 13 has no Dynamic Island, but the code must still supply those layouts. Keep them minimal.
- **A Live Activity also appears on a paired Apple Watch, in the Smart Stack, without any Watch app installed.** This could give the user a rest countdown on the wrist before the Watch is registered. It is a stopgap, not a replacement for the Watch app. Size on the 40 mm Watch: 152 × 69.5 points.
- Sources: [Displaying live data with Live Activities](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities), [Live Activities design guidance](https://developer.apple.com/design/human-interface-guidelines/live-activities), [LiveActivityIntent](https://developer.apple.com/documentation/appintents/liveactivityintent).

## Traps

1. **One alert only.** "Rest over" already arrives as a notification. The Live Activity must not add a second sound or buzz, on the phone or the Watch.
2. **`onChange` has one owner.** Adding the Live Activity must not cut off the Watch's updates.
3. **Every way a workout or rest ends** must update or end the Live Activity: skip, ±15, last set, finish, discard, delete, a Watch change, app killed mid-rest.
4. **It may fail to start,** or the user may turn Live Activities off in Settings. The workout must carry on as normal.
5. **Apple's Workout app runs on the user's Watch during every session** (they start it themselves for warm-up and cooldown). Check that the Live Activity doesn't keep pulling the Watch away from it.
6. **Which sets count (Part B).** Warm-up and drop sets, one-sided exercises (two rows make one set; old history has no side), bodyweight sets (no weight) and cardio (no reps) each need a rule. Only ticked sets in finished workouts count.
7. **Little data at first.** The user has only a few sessions. Every chart must look right with 0, 1 and 2 points.
8. **Growing data.** Don't load the whole history to draw the tab. Keep the calculations in WorkoutCore, with unit tests.
9. **Deleted models:** any view that takes a model guards with `isAlive`. History can be edited, deleted, or have an import undone while Progress is open.
10. **Personal data.** The repo is public: use made-up numbers in tests, previews, mockups and screenshots.

## Decisions the user still has to make (brainstorm these; don't assume)

Part A:
- What the Lock Screen shows between rests, for example the next set, or nothing.
- Buttons on it (−15 / Skip / +15), or display only. Apple advises keeping to a single button.

Part B:
- What a personal record is: heaviest weight, most reps at a weight, estimated one-rep max, or a mix.
- What "top set" means for bodyweight exercises and the treadmill, or whether to leave them out.
- Body metrics: weight only, or waist too? Where and how often are they entered?
- What the tab shows first, and whether an exercise's chart also opens from elsewhere, such as History.

## Constraints and lessons from earlier slices

- **Rules:** everything in `CLAUDE.md`. In particular: Apple frameworks only (ActivityKit, WidgetKit, Swift Charts); $0; `project.yml` and `xcodegen`, never the `.pbxproj`; plain explanations (the user is new to Swift).
- **Offline:** both parts work in airplane mode.
- **Work location:** this folder, not a separate worktree. Git-ignored files the build needs exist only here.
- **Real data:** the iPhone holds the user's real plan and history. UI tests use `-uiTestInMemory`.
- **Simulators slow this Mac down.** Agree a time with the user before booting one, and shut it down straight after. Compile with a `generic/platform=...` destination when no running app is needed.
- **iPhone:** install, run and read logs through the Xcode MCP: `XcodeOpenWorkspace`, `XcodeSwitchRunDestination`, `RunProject`, `GetConsoleOutput`. Ask the user for phone screenshots.
- **Don't change:** Watch embedding stays off in `project.yml`.

## Process and skills (use them)

1. `superpowers:brainstorming` for each part, with mockups; design docs in `docs/superpowers/specs/`.
2. `superpowers:writing-plans`; plans in `docs/superpowers/plans/`.
3. `superpowers:subagent-driven-development`: a reviewer after every task, then a whole-branch review at the end of each part.
4. Project skills: **swiftui-pro**, **swiftdata-pro** (Part B queries), **swift-concurrency-pro** (Part A), **swift-testing-pro**, and **axiom-watchos** for the Smart Stack. No new skill or tool is needed.
5. Apple docs (`DocumentationSearch`) or Context7 for ActivityKit, WidgetKit and Swift Charts. Don't rely on memory.
6. `superpowers:systematic-debugging` for any bug.
7. `superpowers:finishing-a-development-branch` for each part: merge to `main`, and ask before pushing.

## Done means

Part A, on the iPhone 13:
- Tick a set and lock the phone: the Lock Screen counts down the rest and names what's next. At zero it says so, with exactly one alert.
- ±15 and Skip show on it straight away. Finishing or discarding the workout removes it.
- Killing the app mid-rest and reopening leaves no stale or duplicate countdown.
- With Live Activities turned off in Settings, the workout behaves as before.
- What the Watch shows during a rest is recorded in the hand-off.

Part B, on the iPhone 13:
- The Progress tab shows top set per exercise over time, sessions per week and personal records, and the numbers match History.
- Editing or deleting a workout in History changes them.
- Body metrics can be added, corrected and deleted.

Both:
- Unit tests cover the Live Activity's states and all Progress calculations. Unit and UI tests pass.
- The README has a manual test note for each part, and `docs/spec.md` §7 notes slice 7 as built.
- `docs/slices/slice-7-handoff.md` is written after Part A and completed after Part B.

## Out of scope (don't pull in)

- Apple Health, in either direction (slice 6, parked). The Muse connector (8).
- Home Screen widgets, Watch complications and progress screens on the Watch.
- Sharing or exporting progress. The user ruled out a "Copy for Muse" export.
- New exercises and equipment variants.
- The backlog in `docs/roadmap.md`, unless the user asks.
