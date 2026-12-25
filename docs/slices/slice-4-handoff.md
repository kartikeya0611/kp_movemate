# Slice 4 hand-off: Rest timer + Apple Watch

Written 2026-12-25 for the coordinator session and whoever turns on the real Watch. Branch: `slice-4-rest-watch`.
Design: `docs/superpowers/specs/2026-12-25-slice-4-rest-watch-design.md`. Plan: `docs/superpowers/plans/2026-12-25-slice-4-rest-watch.md`.

**The spec §8 check (tick with the phone locked, the Watch counts down and buzzes) is pending registration.** The Watch isn't
registered with the free Apple account yet, so nothing has run on a real Watch. It has run in the simulators only.

## What shipped

- **Watch app:** a set screen (weight and reps change with the Crown, tick button, Double Tap, next set) and a rest screen
  (shrinking edge line, countdown, −15 / Skip / +15, Crown in 5 s steps).
- **Sync:** tick on either device. The phone holds the master copy. The Watch keeps working out of reach and catches up later;
  sets ticked after the workout was finished on the phone are added to it in History.
- **Alerts:** a set ticked on the Watch buzzes the wrist. A set ticked on the phone alerts on the phone, and iOS passes that to the
  Watch when the phone is locked.
- **Phone:** auto-locks as usual during a workout (the keep-awake is gone). "Next:" follows the exercise ticked last.
- No data-model change, no new dependency. Shared logic and its tests are in `Packages/WorkoutCore`.

## Checked

- 469 unit tests pass. All 3 UI tests passed on an iPhone 17e simulator.
- **Watch simulators, 40 and 44 mm:** every screen fits at the default text size; Crown, ticking, Skip, countdown and largest text checked.
- **iPhone + Watch simulators, Watch app embedded:** edit, tick, +15, Crown and Skip reach the phone; a Watch tick wakes the closed
  phone app; the Watch app returns to a running rest after being quit; "Rest over" shows on the Watch over another app, with no
  second alert from the phone; a set ticked after finishing on the phone lands in History.
- **iPhone 13 (by the user):** plan and history kept, rest countdown, "Rest over" with the phone locked, auto-lock during a workout.
  The rest bar's buttons were too small to hit; they now have their own row, 48 points tall. That last change was built and installed
  on the iPhone, but the UI tests were not run again after it.

## Not checked

- **Phone → Watch updates.** The simulator reports the Watch app as not installed, so the phone sends it nothing by itself. For the
  test, a throwaway copy of the Watch app asked the phone for the workout. The sending code is covered by unit tests only.
- Everything on the real-Watch list below.

## Turning on the real Watch

1. **On a borrowed Mac with Xcode 27:** add your Apple ID (Xcode → Settings → Accounts). Connect the iPhone by cable, with the Watch
   unlocked and nearby. Turn on Developer Mode on the Watch (Settings → Privacy & Security).
2. Clone the repo, run `brew install xcodegen`, create `Local.xcconfig` (README, step 4), run `xcodegen`.
3. Choose the **WorkoutWatch** scheme and your Watch, and press Run. This registers the Watch. Then remove your Apple ID from that Mac.
4. **On the work Mac:** in `project.yml`, uncomment `- target: WorkoutWatch` (under "WATCH EMBEDDING") and set
   `INFOPLIST_KEY_WKRunsIndependentlyOfCompanionApp` to `NO`. Run `xcodegen`. This combination builds and runs in the simulators.
5. Run the **Workout** scheme on the iPhone. If the Watch app doesn't appear on the Watch, use the Watch app on the iPhone → Workout → Install.
   That a Mac which can't see the Watch can install this way is an assumption, not tested.
6. Run the list below, then commit the `project.yml` change.

## Real-Watch list

1. **First:** tick a set on the phone, lock it, lower your wrist: exactly one buzz. With the Watch app open, then closed.
2. Tick on the Watch: one buzz on the wrist, phone locked and unlocked.
3. A tick, edit, rest change and finish on the phone each show on the Watch straight away.
4. Tick on the Watch with the phone app in the background, then closed. Change a phone-started rest from the Watch: the phone's alert moves.
5. Leave the phone behind, tick several sets, come back: all arrive with the right times.
6. Double Tap ticks once. The Crown feels right, doesn't stutter, and works soon after a tick and after raising the wrist.
   Keep turning while you tick: the new rest must not change.
7. The rest buttons are easy to hit. On cardio, the "Next:" line isn't cut by the rounded corners.
8. The offline icon doesn't flash when you raise your wrist. Battery over a full session.
9. (Added 2026-12-25 by the coordinator.) With Apple's Workout app running on the Watch, as the user has at every session: the rest buzz still
   arrives, for ticks on the phone and on the Watch, and switching between the two apps is bearable.

## Known limits

- If the phone goes out of range while the Watch app is in the background, a rest started on the phone doesn't buzz the wrist.
- Lowered wrist: the screen may show a dim 0:00 after the rest ends, until you raise it. The buzz is separate.
- On 40 mm, text larger than the default makes the rest screen scroll. The Crown then scrolls instead of changing the rest; the buttons still work.
  The default size has only 2–3 points to spare, so check 40 mm after any change to that screen.
- If the two clocks differ by a second or two, Skip or ±15 may need a second press, or a buzz in the last second can be cancelled.
- When both devices change the same number, the later change wins. An edit still being typed on the phone counts from when it is saved.
- "Discard it and start …" also deletes sets that arrive from the Watch while that question is open.
- A Watch tick arriving just as the workout is closed on the phone can leave a rest running. Skip clears it.
- In rare cases there is a spare buzz. The design prefers that to a missing one.

## Asked for later

- A live countdown on the Lock Screen. The user missed it when testing and chose to leave it in slice 7 (Live Activity).

## Decisions made while building

- Finishing late: a workout with "Nothing logged yet" is kept instead of discarded if a Watch set arrives first.
- A Watch tick uses the Watch's numbers when the phone's reps box is empty, so the tick isn't lost.
- Sets, exercises and workouts deleted in History stay deleted, even if a late Watch tick arrives.
- If a finished workout's start was moved in History, late ticks move by the same amount.
- A tick counts once within 1 second, so a double press can't tick two sets.
- After a tick, the Crown must be still for half a second before it changes the rest.
- A rest running while the app updates from slice 3 is dropped once.
- `RestController` moved into WorkoutCore so its logic has unit tests.
