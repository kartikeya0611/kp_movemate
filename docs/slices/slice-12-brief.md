# Slice 12 brief: gym fixes

From the coordinator session, 2026-12-29. You are the worker for this slice. **It runs at the same time as slice 10 (backup), in its own folder: read "Working next to slice 10" first.** Then read `CLAUDE.md`, `docs/roadmap.md`, `docs/slices/slice-7-handoff.md` and `docs/superpowers/specs/2026-12-25-slice-7a-lock-screen-timer-design.md`. Baseline on `main`, without slice 10: 845 package tests, 58 inbox tests, 21 UI tests.

## Working next to slice 10

Another session is building the backup in `/Users/coditas/Desktop/kp_projects/kp_movemate`, on branch `slice-10-backup`. You work in `/Users/coditas/Desktop/kp_projects/kp_movemate-slice-12`, on branch `slice-12-gym-fixes`. The coordinator has set that folder up.

- **Never edit, build, commit or switch branches in the other folder,** and check that every absolute path you use, including XcodeBuildMCP's project path, points to yours.
- **Simulator:** use **iPhone 17**. Slice 10 uses iPhone 17e. Stop only simulators you started, and shut them down when you're done.
- **UI tests** that paste use the Mac's shared clipboard, so they can fail while the other session runs its own. Run a failed one again before looking for a bug.
- **Most checks run on the simulator:** screens, countdown, relaunch, logging, the card's look. The iPhone is needed only for what a simulator can't show: alerts, sound and touch on a locked phone, and the Watch.
- **The iPhone is shared.** For the Part 1 trial use a small separate test app with its own name and bundle ID, so the real app isn't touched. Ask the user before each use, in case slice 10 needs the phone. Remove the test app afterwards.
- **Never install this branch's Workout app on the iPhone before slice 10 is merged into it.** It would replace the version with the backup.
- **Slice 10 is merged first.** When it is, merge `main` into your branch, solve conflicts keeping both sides, run all tests again, then do the iPhone checks and merge. If you finish earlier, stop there and tell the user.
- Files both slices are likely to change: `WorkoutApp.swift`, `RootView.swift`, `AppState.swift`, README and `docs/spec.md`. Keep your changes there small.

## Goal

The user trained with the app for the first time on 2026-12-29. Fix what got in their way:

1. **One notice when a rest ends, not two.** Today the Lock Screen card stays on 0:00 with the next set, and a "Rest over" notification below it names the same set. The user wants "only the timer getting converted into notification of the next exercise".
2. **A countdown for the treadmill and other cardio.** Start it from the row's minutes (15 minutes counts down from 15:00), and tell the user when it is done.
3. **Fewer touches on the Watch.** Apple's Workout app stays in front, so seeing the next set or the time left takes 2 or 3 touches.

## Decided by the user (don't re-open)

- **Apple's Workout app keeps running in every session** (2026-12-29). Our app never replaces it and never starts its own workout session on the Watch.
- Every rest's end must be heard or felt, exactly once. The alert may never get lost for the sake of a cleaner screen.
- The phone locks itself during a workout. No keep-awake.
- The card is on screen for the whole workout, comes back if swiped away, and Skip is its only button.
- $0, Apple frameworks only.

## Part 1: one notice

**Why there are two:** with the phone locked, iOS pauses the app, so it can't change the card when the rest ends. Only the notification, handed to iOS beforehand, still arrives. The card's `staleDate` didn't redraw it in the slice 7 trial.

**Try this first, with throwaway code on the locked iPhone 13.** Apple documents each piece; the combination is untested:

1. When a rest starts, schedule a second card for the moment it ends: `Activity.request(attributes:content:pushType:style:alertConfiguration:start:)`. It shows the next set and has its own alert and sound.
2. End the resting card with `dismissalPolicy: .after(endOfRest)`, so iOS removes it at that moment.
3. Leave out the "Rest over" notification for that rest.

Write down what happens on the locked phone: is there a gap or an overlap; is the alert heard and felt; does it work in silent mode, in a Focus, and in Low Power Mode; what appears on the Watch while Apple's Workout app runs; how late can it be?

**What makes it hard:**
- **An ended card can't be changed any more.** Skip, −15, +15, unticking, a corrected next set, finishing or discarding must each remove both cards and start again. Skip runs in the background; Apple allows starting a card there only from a `LiveActivityIntent`, which `SkipRestIntent` is.
- **A scheduled card can only be requested with the app on screen, or from such a button.** A rest started by a tick on the Watch arrives in the background. That needs another answer, for example today's notification.
- `ActivityCardPresenter` assumes one card and treats `.pending` as not running. `takeOverRunningCard` and `endSurplusCards` must know about the scheduled one after a relaunch.
- iOS limits how many cards an app may have, and scheduled ones count.
- If Live Activities are switched off or a request fails, the notification must still come.

**If it isn't reliable, stop and show the user the simpler choices** with pictures. For example: the card shows only the countdown while resting, and the notification alone names the next set.

## Part 2: cardio countdown

**Today:** a cardio row has minutes, speed and incline and a tick. `RestRules.restSeconds` returns nil for cardio, so nothing counts down. The walk is usually the last exercise, with no rest after it.

**What exists to build on:** `RestTimer` and `RestController` (survives a relaunch, schedules the notification), `RestBar`, and the card's countdown.

**Traps:**
- The bar, card and alert all say "Rest". A walk needs its own words: "Walk", then "Time's up" or whatever the user picks.
- Only one countdown at a time. Decide what happens when a set is ticked while a walk is running.
- `RestTimer` is saved in `UserDefaults` and sent to the Watch (`WatchPayload`). An old saved one must still load, and the Watch app must keep building and working.
- Minutes can hold decimals, and can be changed while the countdown runs.
- `skip()` is called when a workout finishes or is discarded. The countdown must end then too, with no late alert.
- What gets logged must be true: stopping after 9 of 15 minutes must not quietly log 15.
- The logged workout, the backup format and what Muse reads don't change.

AlarmKit is an option for this end only: Apple says its alert overrides silent mode and Focus and is forwarded to the Watch. It has to be stopped by hand, developers report late alarms on locked phones, and it asks for a permission. Use it only if the user prefers it to a normal notification.

## Part 3: the Watch

Our Watch app isn't on the real Watch yet (registration is pending), so this part is about the card in the Smart Stack.

1. With the user, look at the Live Activity settings for our app (Watch app on the iPhone, Smart Stack, Live Activities). Write down the exact choices, and which one needs the fewest touches while Apple's Workout app runs.
2. Check that the end of a rest is felt on the wrist and names the next set, so there is often no need to look.
3. Put the best settings in the README.

If nothing helps further, say so plainly in the hand-off. Don't build Watch features that can't be tested on the real Watch.

## Decisions the user still has to make (brainstorm these, with mockups)

- **At zero, what should the one notice look like,** and what stays on the card until the next tick?
- **Starting the walk:** a play button on the row, or does the countdown start in another way?
- **At the end of the walk:** tick the row by itself, or only tell the user? (Recommended: tell them, and let them tick, since they may walk on.)
- **Stopping early and pausing:** is pause needed at all? (Recommended: no pause; "Stop" offers the minutes really done.)
- **How loud:** a normal notification, or an alarm that must be stopped?

## Constraints and lessons from earlier slices

- **Rules:** everything in `CLAUDE.md`. Works in airplane mode.
- **UI:** clean screens, nothing that needs explaining. The whole app gets a new look in slice 13, so keep changes small and in today's style.
- **No data-model change.** If one seems needed, ask first.
- **Timer logic goes in WorkoutCore,** with unit tests.
- **Work location:** the separate folder and branch above.
- **Commits** use the GitHub no-reply address already set for this repo. The repo is public: no secrets or real workouts.
- **Simulators:** no need to ask before booting them. Shut them down straight after. Alerts on a locked phone can only be judged on the iPhone.
- **iPhone:** make a backup first (slice 10), then install over the existing app with the skill `renewing-the-iphone-app` or the Xcode MCP. **Never delete the app.**
- **Don't change:** the inbox, or Watch embedding in `project.yml`.

## Process and skills (use them)

1. The Part 1 trial.
2. `superpowers:brainstorming` with mockups; design doc in `docs/superpowers/specs/`.
3. `superpowers:writing-plans`: plan in `docs/superpowers/plans/`.
4. `superpowers:subagent-driven-development`: a reviewer after every task, then a whole-branch review that asks "when could an alert be lost, or come twice?"
5. Project skills: **swiftui-pro**, **swift-concurrency-pro**, **swift-testing-pro**; **axiom-watchos** if Watch code changes.
6. Apple's documentation (Xcode MCP) and Context7. Don't rely on memory.
7. `superpowers:finishing-a-development-branch`: merge to `main`, and ask before pushing.

## Done means

- On the locked iPhone, the end of a rest shows one notice with the next set, heard or felt once, also after Skip, −15, +15 and a relaunch. Or the user chose a simpler version after seeing the trial.
- A rest started from a Watch tick still alerts exactly once (checked in the simulators).
- A 15-minute walk counts down on the workout screen and on the locked phone, survives a force-quit, and tells the user at the end.
- Stopping early logs the real minutes.
- Finishing or discarding a workout leaves no card and no late alert.
- The best Watch settings are in the README, with an honest note on what stays as it is.
- Unit and UI tests pass. README has "Manual test — slice 12", and the slice 7 list matches the new behaviour.
- `docs/spec.md` §7 says what was built, and `docs/slices/slice-12-handoff.md` is written.

## Out of scope (don't pull in)

- The new look, the muscle map and the Plan tab (slices 13 and 9).
- Our own workout session on the Watch, and Apple Health.
- Heart rate, distance or automatic treadmill data.
- The rest of the backlog.
