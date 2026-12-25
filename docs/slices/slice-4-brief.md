# Slice 4 brief: Rest timer + Apple Watch

From the coordinator session, 2026-12-24. You are the worker for this slice. Read this brief, then `CLAUDE.md`, `docs/roadmap.md` and `docs/spec.md` (§2 items 1–2, §4 items 3 and 5, Watch screens, §7 slice 4, §8 first acceptance check).

## Goal

The headline Watch feature: after the user ticks a set, the Apple Watch counts down the planned rest and buzzes at zero, **even with the iPhone locked in a pocket**. The Watch shows the current exercise and set, has a tick button, and offers +30 s, pause and skip. The spec's line: "The Watch owns its rest timer (stores the end time, schedules a local notification)."

## Blocker: check this before brainstorming

Free signing can only install a Watch app once the Watch has been registered to the user's Personal Team by Xcode. This work Mac can't see the Watch (company security software). The agreed plan is a one-time registration on a **borrowed Mac**. The steps are in the auto-memory note "Watch install plan" and in `project.yml`'s "WATCH EMBEDDING" comment.

**Decided with the coordinator (2026-12-25):** the registration has **not** happened yet, and the user chose to build slice 4 now, **in the simulator**.
- Build and verify against the paired Watch simulator (iPhone simulator + Watch simulator).
- Keep Watch embedding **off**: don't uncomment the `- target: WorkoutWatch` line, because it breaks the iPhone device build. Phone-side changes still go onto the iPhone as usual.
- Mark the real-Watch acceptance check "pending registration". After the borrowed-Mac step, a short follow-up turns embedding on and runs that check. Design so that follow-up is small, and list its exact steps in the hand-off.

Don't suggest getting around Kaspersky or the MDM, third-party sideloaders, or a paid account unless the user raises it. The README and the memory note list the fallbacks.

## What exists

- **Phone rest countdown (slice 2):**
  - `Packages/WorkoutCore/Sources/WorkoutCore/Session/RestTimer.swift` is a value type with an end time, `remaining(at:)`, `adding(seconds:now:)` and `isFinished(at:)`.
  - `App/Workout/RestController.swift` starts, adjusts by ±15 s, skips, restores after relaunch from `UserDefaults`, and schedules the "Rest over" local notification.
  - Rest rules live in `Session/RestRules.swift` (WorkoutCore) and are unit-tested:
    - unilateral: rest starts after the R row;
    - drop sets: no rest;
    - cardio or 0 s: no rest.
  - The rest bar reads "next: Set N · Exercise".
- **Watch target:** `Watch/WorkoutWatchApp.swift` is a placeholder screen. The `WorkoutWatch` scheme runs on its own in the Watch simulator (`WKRunsIndependentlyOfCompanionApp: YES`). It isn't embedded in the iPhone app yet.
- **The Watch target doesn't link WorkoutCore yet.** Add the package dependency to `WorkoutWatch` in `project.yml`. The package already lists watchOS as a platform.
- **No WatchConnectivity code exists yet.**
- **Baseline (checked 2026-12-25 on `3f84006`):** `swift test` in `Packages/WorkoutCore` passes, 242 tests. The UI tests and app builds were not re-run.
- **Simulators:** Apple Watch SE 3 (40 mm and 44 mm) simulators exist but aren't paired with a phone. The existing pairs use Series 12 and Ultra 4. iPhone 17e isn't in any pair, so `xcrun simctl pair <SE 3 id> <iPhone 17e id>` is the natural choice. There is no iPhone 13 simulator.
- All workout data lives in SwiftData on the phone. The Watch has no store.

## Technical risks to settle first

Settle the first one with a small throwaway test before the design is final. The others shape the design.

1. **Can the two simulator apps talk with embedding off?** The iPhone app should only send when `isWatchAppInstalled` is true, and nobody has checked whether that holds when the two apps are installed separately. If it doesn't, turn the embed line on **locally for simulator builds only** and never commit it: the iPhone device build needs it off. Slice 1 found that xcodegen can't embed for simulator builds only.
2. **Queued transfers don't work in the simulator.** According to `axiom-watchos` (`watch-connectivity.md`), it supports none of `transferUserInfo`, `transferFile` or `transferCurrentComplicationUserInfo`. Anything that relies on them goes on the pending real-Watch list. Apple's own sample also asks for physical devices.
3. **The Watch app may be asleep when the phone ticks a set.** This is the hard part of the goal. Apple's docs say background transfers aren't immediate, and an extended runtime session can only be started or scheduled while the Watch app is active. Its types are self care, mindfulness, physical therapy and smart alarm, to be chosen by the app's intended use. A workout session (`HKWorkoutSession`) keeps a Watch app running, but it is HealthKit (slice 6), and spec §2 says the rest timer must not depend on HealthKit. Put this trade-off to the user; don't pull HealthKit in on your own.
4. **Two "Rest over" alerts.** The phone already schedules one. Check how it behaves on the Watch when the phone is locked, so the user doesn't get two buzzes for one rest.

## Decisions the user still has to make (brainstorm these; don't assume)

- **Watch controls:** ±15 s (as on the phone) or the spec's +30 s / pause / skip? Should the two match?
- **Ticking on the Watch:** does it tick the next unticked row on the phone, with the phone's values (prefilled weight and reps)? Can weight and reps be changed on the Watch, or only on the phone?
- **When the two disagree:** for example, the phone isn't reachable, or both tick at once. What wins, and what does the Watch show while it's out of touch with the phone?
- **When the rest ends:** a haptic only, a notification, or both? What if the Watch screen is off?
- **Watch app not open:** if a set is ticked on the phone while the Watch app is closed or asleep, what should happen? (See technical risk 3.)
- **Launching:** does starting a workout on the phone open anything on the Watch, or does the user open the Watch app?

## Constraints and lessons from earlier slices

- **Rules:** everything in `CLAUDE.md`. In particular:
  - xcodegen only; never edit the `.pbxproj`;
  - Swift Testing for timer logic;
  - a manual test note for UI;
  - explain things in plain terms (the user is new to Swift).
- **Work location:** work in this folder on a branch `slice-4-rest-watch`, not a separate worktree. Git-ignored files the build needs (`Local.xcconfig`, `history.json`, exercise images) exist only here.
- **Shared logic:** timer and sync logic goes in WorkoutCore, which already builds for watchOS. Reuse `RestTimer` and the rest rules; don't duplicate them on the Watch.
- **Deleted models:** SwiftUI can redraw a view holding a deleted SwiftData model. Any view that takes a model must guard with `isAlive` (`App/Workout/PersistentModel+Alive.swift`). Slices 2 and 3 each crashed on this before the guard went in.
- **Tests:**
  - UI tests use the `-uiTestInMemory` launch argument;
  - never tap destructive actions against the simulator's or the phone's real store;
  - the iPhone holds the user's real plan and history.
- **iPhone:** install, run and read logs through the Xcode MCP: `XcodeOpenWorkspace`, then `XcodeSwitchRunDestination` to the user's iPhone, `RunProject`, `GetConsoleOutput`. XcodeBuildMCP here only drives simulators. The first device build may ask for the Mac login password (codesign keychain prompt). Claude can't capture the Mac screen (no Screen Recording permission); ask the user for phone screenshots instead.
- **Phone clipboard:** to see what the iPhone clipboard holds, have the user copy on the phone, then run `pbpaste` (Universal Clipboard).
- **Commits:** end with the attribution lines the session's own instructions give.

## Process and skills (use them)

1. `superpowers:brainstorming`: the decisions above (the blocker is already settled); design doc in `docs/superpowers/specs/`.
2. `superpowers:writing-plans`: plan in `docs/superpowers/plans/`.
3. `superpowers:subagent-driven-development`: a reviewer after every task, then a whole-branch review at the end.
4. Project skills, while writing and reviewing:
   - **axiom-watchos:** app structure, Watch Connectivity and background behaviour. It only mentions extended runtime sessions in passing, so use Apple's docs for that;
   - **swift-concurrency-pro:** WatchConnectivity delegates and timers;
   - **swiftui-pro**, **swiftdata-pro** and **swift-testing-pro**.
5. Context7 or Apple docs (`DocumentationSearch`) for WatchConnectivity, watchOS notifications and haptics, and `WKExtendedRuntimeSession`. Don't rely on memory.
6. `superpowers:systematic-debugging` for any device bug.
7. `superpowers:finishing-a-development-branch`: merge to `main`, and ask before pushing.

## Done means

- The slice's spec items work in the Watch simulator, paired with the iPhone simulator. Anything the simulator can't show is listed in the hand-off as pending the real Watch.
- On real hardware, the spec §8 check passes: start Pull day, tick a set with the phone locked, and the Watch counts down the planned rest and buzzes at zero. If the Watch isn't registered yet, this is "pending registration", and the hand-off must say so plainly.
- The phone's existing rest countdown still works; unit and UI tests pass.
- Merged to `main`, with `docs/slices/slice-4-handoff.md` written (see `docs/roadmap.md`).

## Out of scope (don't pull in)

- Lock Screen Live Activity (slice 7) and time-sensitive notifications (impossible on a free account).
- Plan editor (2b), demos (5), HealthKit (6) and the Muse connector (8).
- The slice 3 backlog in `docs/roadmap.md`, unless the user asks.
