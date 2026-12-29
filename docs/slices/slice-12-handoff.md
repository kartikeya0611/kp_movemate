# Slice 12 hand-off: gym fixes

Written 2026-12-29 for the coordinator session. Branch: `slice-12-gym-fixes`, not merged.
Brief: `docs/slices/slice-12-brief.md`. Design: `docs/superpowers/specs/2026-12-29-slice-12-gym-fixes-design.md`.
Plan: `docs/superpowers/plans/2026-12-29-slice-12-gym-fixes.md`.

**This branch's app has not run on the real iPhone or the real Watch.** Only a small trial app has, before the build. The app itself ran in the simulators.

## What was built

- **One notice when a rest ends.** The Lock Screen card changes to "Rest over" with the next set and gives the one alert. iOS makes the change, so it
  works with the app closed. The old notification is now only the fallback, for when the card can't be used.
- **A countdown for cardio.** "Start 15 min" under the row uses the row's minutes. The time runs on the workout screen and on the card, survives a
  force-quit, and ends with one "Walk done". The user ticks the row.
- **Honest minutes.** Stop offers "Log 11 min", "Keep walking" or "Cancel the timer". Ticking the row early asks the same.
  Finish asks about each walk that was started and not logged. After a walk ends, its Start button stays away until the row is ticked.
- **The Watch:** the best settings are in README, "On the Watch, with Apple's Workout app running". No Watch app code changed.
- No data-model change and no new dependency. The backup format and what Muse reads are the same.

**How it works:** when a rest starts, the app asks iOS for two cards: the one that counts, removed at zero, and a second one that starts at zero with the alert.
The notification is cancelled only once both exist, and set again before they are taken away. If a step fails, two alerts are possible, but not none.

## Tests

Run on 2026-12-29 at `f8bb30b`, after the code review's fixes (later commits change only documents):

| Tests | Result |
|---|---|
| Package | 951 pass (930 + 21) |
| Inbox | 58 pass |
| UI, iPhone 17 simulator | 35 run, all passed at once |

- `testRefusedDayNameAsksAgain` (plan editor) passed this time. It is known to fail now and then: the slice 8 hand-off lists it, and it failed once in this slice too.
- `testFinishLogsAWalkThatRanOut` failed once before the fixes, on an overloaded Mac. It now waits for the tab to change.
- Some package tests use the real clock and a 90-second rest, and fail on an overloaded Mac. Run them on a quiet one, not beside the UI tests.

> **TO FILL IN after merging `main`:** final counts: package ____, inbox ____, UI ____. Final commit: ________.

## Checked in the simulators

iPhone 17 (iOS 27.3), phone locked unless noted. All passed.

- **Rest:** countdown on the card; app closed mid-rest; at zero "Rest over" with the next set. One alert in the system's log, and no notification.
- **1-minute walk:** the same, with "Walk done". Reopening the app mid-walk kept the time.
- **Finish during a walk** (phone unlocked): under 30 seconds there is nothing to log; after that "Log 1 min and finish" logged 1 minute. Then no card and no late alert.
- **Finish during a rest** (phone unlocked, then locked): no card and no late alert.
- **A rest ticked on the paired Watch** (Apple Watch Ultra 4): shortened with −15 there, it gave one alert, on the Watch. None on the phone.
  This needed a throwaway copy with the Watch app built in, which asked the phone for the workout: the simulator never sends it by itself.
- **While building:** +15, Skip on the Lock Screen, swiping the card away, and a crash between the two cards.

## The trial on the real iPhone and Watch

Done before the build with a separate app, "Rest Trial", since removed:

- One notice at zero. Skip worked on the Lock Screen. After +15 only one alert came. The Watch tapped the wrist.
- With the app open there was only a sound. The pulled-down notifications showed the next exercise.
- In Low Power Mode with the phone locked, the screen lit up and the sound came.
- In a Focus the card changed without a sound. Accepted: the user uses none at the gym.
- On the Watch the time was cut to "0…". That was the trial's own layout. The real card has a small layout, checked only in pictures at 152 × 69.5 points, the size on a 40 mm Watch.

## Not checked

- Anything with this branch's app on real devices: sound, vibration, and whether the time can be read on the wrist.
- The card in the Watch's Smart Stack, and the README's Watch settings compared with each other.
- In airplane mode, whether the end is felt on the Watch. [Apple says](https://support.apple.com/en-us/108369) other companies' apps
  send notifications to the Watch only while the iPhone is on a network.
- Live Activities switched off mid-rest, and VoiceOver on the new card.

## Known limits

- **Focus:** any Focus silences the alert; the card still changes.
- **Only once our Watch app is on the real Watch, and accepted by the user with the design:** after −15, +15, Skip or another tick from the
  Watch while the phone app is in the background, the phone may show no card until the app is opened. The alert still comes.
- **Also only once our Watch app is on the real Watch.** The worker decided to leave these; the user hasn't been asked about them:
  - A rest started on the Watch with the phone locked: the Watch gives the alert, and the phone's card stays on 0:00 until the app is opened. Seen in the simulator.
  - If the Watch app comes into reach mid-rest and the next set is then edited, the card keeps the old numbers until zero.
  - If the Watch comes into reach mid-rest and a message to it then fails, two alerts are possible.
  - A walk that ends while a rest started on the Watch is still running can lose its "Walk done" alert, with the phone app in front. Known from reading the code, not seen.
- If the next set is edited in the last 5 seconds of a rest, the card shows the old numbers until zero. The alert is then certain.
- **After a crash** at a bad moment two alerts are possible.
- The fallback notification names the set that was next when the rest started.
- A walk isn't sent to our Watch app; the card shows it on the wrist.
- The time left during a rest still takes a few touches on the Watch, because Apple's Workout app stays in front.

## What is left

1. Done: the fixes from the code review.
2. **Slice 10 merges into `main` first.** Then merge `main` into this branch and keep both sides. Slice 10 also changes `RootView.swift`, `AppState.swift`,
   `WorkoutApp.swift` and `RestController.swift`, and probably README and `docs/spec.md`.
3. Run all tests again and fill in the line above.
4. With the user's OK: make a backup, then install over the existing app on the iPhone. **Never delete the app.** Don't install this branch before slice 10 is in it.
5. The user sets the Watch once (README) and trains as usual. "Manual test — slice 12" lists what to notice; there is no separate test session.
6. Merge to `main`, and ask before pushing.
