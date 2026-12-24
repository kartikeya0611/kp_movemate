# Slice 4 — Rest timer + Apple Watch: design

Date: 2026-12-25 · Brief: `docs/slices/slice-4-brief.md` · Spec: `docs/spec.md` §2, §4, §7, §8 · Branch: `slice-4-rest-watch`

Items marked **[call]** are the designer's choices, not something the user asked for. Everything else in Goals and Screens was agreed with the user.

## Intent

In the gym the user ticks a set on whichever device is handy, the iPhone or the Watch. Rest then counts down, and they are told when it ends: on the wrist if they ticked on the Watch or the phone is locked, on the phone if they are using it. The Watch shows only what is needed mid-workout: the current set and the next one.

The user is new to Swift: plain, well-structured code; no clever abstractions.

## Goals

1. **Tick from either device.** Both show the same workout. A tick on one appears on the other and starts the planned rest by the existing `RestRules`.
2. **One alert per rest, on the right device.** A set ticked on the Watch always buzzes the wrist. A set ticked on the phone alerts on the phone while it is unlocked with its screen on, and on the Watch once it is locked, even with the Watch app closed.
3. **Edit the current set on the Watch**: tap a number, turn the Digital Crown.
4. **Show the next set** with its weight and reps, on both the set screen and the rest screen.
5. **Rest screen**: a glowing line round the screen edge that shrinks, large digits, −15 / Skip / +15, and the Crown to change the time.
6. **Double Tap** (thumb and finger pinched twice) ticks the set.
7. **Works with the phone out of reach**: the Watch keeps ticking and timing, shows that it is offline, and catches up later. No tick is lost.
8. **Light on battery**: no continuous animation, no per-second messages, no background session.

## Non-goals

- HealthKit, heart rate, workout sessions (slice 6). Live Activity (slice 7). Time-sensitive notifications (impossible on the free account).
- On the Watch: the exercise list, choosing another exercise, adding or removing sets, notes, unticking or correcting a ticked set, starting or finishing a workout. All of these stay on the phone.
- A pause button. The user chose −15 / Skip / +15 to match the phone; this replaces the spec's "+30 s / pause / skip".
- Opening the Watch app automatically when a workout starts. Only HealthKit's workout feature can do that; the user opens it.
- Any SwiftData schema change. Any third-party dependency.

## Anti-goals

- Two buzzes for one rest in normal use.
- A tick made on the Watch that disappears.
- A stale Watch overwriting newer numbers typed on the phone.
- Breaking the phone's rest bar or the iPhone device build. Watch embedding stays **off** in committed `project.yml`.

## Approaches considered

1. **Phone is the master copy, the Watch keeps a working copy. Chosen by the user.** Data stays in one place and the rest rules are reused. The cost is a carefully tested list of unsent changes.
2. **A full SwiftData store on both, synced both ways.** The Watch could run whole workouts alone, but with far more code, more battery use and more ways to disagree. Not needed for "current set and next set".
3. **Watch as a remote control.** Simplest, but fails goal 7. Ruled out.

## How it fits together

```
iPhone                                            Watch
SwiftData store (master)                          last snapshot + unsent commands (JSON on disk)
   │ save                                            │ user ticks / edits / changes the rest
WatchLink ── snapshot (whole workout + rest) ──────► WatchModel ► screens
   ▲ applies the command, saves, answers             │
   └────────────── command (tick, edit, rest) ◄──────┘
```

### Shared code in WorkoutCore (pure values, unit-tested)

- **`WorkoutSnapshot`** (`Codable`, `Sendable`): protocol version, revision (always increasing), workout id and title, ordered exercises, the running rest and its owner (or nil), and the ids of recently applied commands.
  - Each exercise: slot id, name, kind, rep range, ordered set rows.
  - Each row: set id, set number, how many sets, type, side, the `SetValues` numbers, `completedAt`, and `restAfterTick`. The phone fills `restAfterTick` from `RestRules`, so the Watch never repeats those rules.
  - The whole workout is sent, because the Watch must be able to continue offline. It is a few kilobytes.
- **`WatchCommand`** (`Codable`, `Sendable`): id, workout id, `madeAt`, and one of:
  - `tick(setID, values, valuesChangedAt)`: tick and numbers arrive together. `valuesChangedAt` is when the numbers were last turned on the Watch, or nil if they were only shown, never touched;
  - `edit(setID, values)`;
  - `setRestEnd(setID, endsAt)`: an absolute time, so applying it twice is harmless;
  - `skipRest(setID)`.
- **`SetQueue`**: picks the current row and the one after it. One rule for both devices (below).
- **Overlay**: a pure function giving "last snapshot + unsent commands = what the Watch shows".
- **`RestTimer`** also records when the rest started, so the edge line can show the fraction left. Adding time lengthens the whole.

### Current and next set **[call]**

- Stay with the exercise ticked most recently until its rows are done, then take the first exercise in order with rows left. This follows the user when a machine is busy and they go out of order; they switch by ticking a set of the other exercise on the phone.
- Inside an exercise: the first unticked row after the last ticked one; if there is none, the first unticked row. A skipped warm-up therefore never blocks the Watch.
- Warm-ups count as rows, otherwise they could not be ticked from the Watch.
- The phone's "next:" label and the notification text use the same rule, replacing "first unticked working row". Existing `nextUpLabel` tests change to match.

### iPhone side

- **`WatchLink`** (App target) wraps `WCSession`. It is created in `WorkoutApp.init`, not in a view: a message from the Watch can launch the app in the background, where no screen may exist. `AppState` (with its `RestController`) moves up to `WorkoutApp` for the same reason, and the rest is restored there.
- **Sending:** after any save, or any rest change, it builds a snapshot of the unfinished workout. If that differs from the last one sent, it sends it: always as the application context (latest one wins, delivered when the Watch app next runs), and also as a live message when the Watch is reachable. Bursts are combined over about 0.3 s. Finishing or discarding sends "no workout".
- **Receiving:** apply the command on the main actor through `WorkoutSession`, save, then reply with the new snapshot. Failures are logged, not shown as phone alerts.
- **Latest change wins, per set.** The phone keeps, for the active workout, when each set's *values* and its *tick* last changed. These are separate, so an older Watch tick is never thrown away because the numbers were edited later. A command applies only the parts newer than what is recorded. Numbers the user did not touch on the Watch never overwrite the phone's: ticking a set that shows an out-of-date 70 kg keeps the 72.5 kg typed on the phone. The record lives in `UserDefaults` and is cleared when a new workout starts (no schema change). Phone edits and ticks update it too.
- **The rest has its own "last changed" time.** A delayed Watch Skip or time change never undoes a newer one made on the phone, and one meant for an earlier rest is ignored.
- **Same set ticked on both:** counted once; the earlier completion time is kept, and the newer values win.
- **Late ticks after the workout has closed.** `WorkoutSession.finish` deletes unticked rows, and a workout with no ticks on the phone can only be discarded (`WorkoutStarter.finishAndStart` does that by itself). Ticks still waiting on an offline Watch would then have nowhere to go. So the phone keeps the last snapshot of the 3 most recently closed workouts for 7 days **[call]**:
  - *Finished:* a late tick recreates the missing row (and exercise slot) as ticked. If it is later than `finishedAt`, the workout's end and duration extend to it.
  - *Discarded with nothing ticked on the phone:* a late tick recreates the workout in History, finished at its last tick.
  - *Discarded with ticked sets on the phone, or deleted from History:* the user meant it. Late ticks are acknowledged and dropped, as are ticks for a set the user deleted.

### Watch side

- **`WatchModel`** (`@Observable`, main actor) holds the last snapshot and the unsent commands, saves both to disk on every change, and restores them at launch.
- Every action changes the screen at once, then is queued and sent. A command leaves the queue only when a snapshot lists its id as applied.
- **Sending:** a live message when the phone is reachable (this can wake the phone app in the background). Unsent commands are retried when the phone becomes reachable and when the Watch app opens. Each is also handed to `transferUserInfo`, which the system delivers even if the Watch app is asleep. Commands are safe to receive twice. `transferUserInfo` does not work in the simulator, so that part is checked on the real Watch.
- Crown edits are sent about 1 s after the last turn, or with the tick, whichever comes first.
- A snapshot with an older revision than the one held is ignored.
- Every Watch Connectivity background task must be completed, or watchOS terminates the app.

### Who sounds the alert

The device you tick on decides (user, 2026-12-25). A running rest records its owner, phone or Watch.

| Ticked on | Phone is | Alert goes to |
|---|---|---|
| Watch | Locked or unlocked | The Watch, always: its own local notification |
| Phone | Unlocked, screen on | The phone: the existing "Rest over" notification |
| Phone | Locked | The Watch, on the wrist and unlocked: iOS forwards the phone's notification |

- **Only the owner schedules a notification.** The other device shows the countdown but schedules nothing. For a Watch-owned rest the phone's rest bar still counts down, with its usual haptic only if the workout screen is open.
- **Changing or skipping a rest from the other device:** the change is sent to the owner, which moves or removes its own notification. If the owner can't be reached, the device making a time change also schedules an alert at the new time. The owner may then alert at the old time as well. Accepted: a spare buzz is better than none **[call]**.
- **A phone-owned rest while the two are out of touch:** the phone's alert can't reach the wrist. If the Watch app is running and sees the phone become unreachable, it schedules its own alert, and removes it if the phone comes back first.
- **A new tick on either device** replaces the rest and its owner. If the old owner can't be reached, its old alert may still fire. Accepted.
- The Watch asks for notification permission the first time a rest starts there.
- For a phone-owned rest the Watch app adds no haptic of its own **[call]**, to avoid a double buzz. How a forwarded alert behaves with the Watch app on screen is on the real-Watch checklist.
- A tick that arrives after its rest would have ended starts no rest. A late tick never replaces a rest started by a newer tick.

**The phone auto-locks as usual during a workout** (user, 2026-12-25). The keep-awake added after slice 2 is removed, to save battery; it also means a phone put down after a tick soon locks, so the alert reaches the wrist.

This changes the spec's "The Watch owns its rest timer" to "the device you tick on owns the rest's alert". Update `docs/spec.md` §2 and §4 as part of the slice.

## Watch screens

Layout B, chosen by the user from mockups. Colours follow the phone: black, lime `#C8F031`, grey cards. Must fit the 40 mm and 44 mm SE 3.

**Set screen**
- Top: "Set 2 of 3" ("Set 2 of 3 · L" for one-sided exercises, "Warm-up", "Drop set"). Below it, the exercise name on one line.
- Middle: weight box, reps box, round lime tick button. Tapping a box outlines it in lime and gives it the Crown.
- Bottom card, "Next set": "70 kg × 10" and "Set 3 of 3". When the next row belongs to another exercise: "55 kg × 12" and "Set 1 · Seated Cable Row". No card when nothing follows.
- Crown steps **[call]**: weight 0.5 kg, reps 1. Below 0 kg becomes "BW" (bodyweight, no weight). Limits: 0–500 kg, 0–100 reps.
- Empty reps show "–" and the tick is disabled, as on the phone. The first Crown turn starts from the low end of the rep range, or 8.
- **Cardio [call]** (each plan day ends with an incline walk): three boxes, minutes (step 1), km/h (0.1) and incline % (0.5), with a wide tick below and the next set as one line instead of a card.
- Double Tap triggers the tick, on this screen only, so it can't skip a rest by accident **[call]**.

**Rest screen** (replaces the set screen while a rest runs)
- A line round the screen edge that shrinks as the rest runs; large white digits; −15, Skip, +15; the next-set card.
- Here the card shows the set about to be done: resting after set 2, it shows set 3. (On the set screen, doing set 2, it also shows set 3.)
- The Crown changes the rest in 5 s steps **[call]**. The end never moves before now.
- For the last 10 s the line is orange. At zero it returns to the set screen.

**Other states**
- No workout: "Start a workout on your iPhone".
- Everything ticked: "All sets done. Finish on your iPhone."
- Offline: a small "phone not connected" icon at the top while the phone is unreachable or commands are unsent. No alerts or blocking messages.

**Battery**
- The rest screen redraws once a second while the screen is on. With the wrist down it asks for one update a minute until the last minute, then one a second, and hides the seconds when the system updates by the minute. The edge line is dimmed.
- Time left always comes from the stored end time, never from a counter.

## Project changes

- `project.yml`: add the `WorkoutCore` package to `WorkoutWatch`. The embedding line stays commented out.
- `-uiTestInMemory` turns `WatchLink` off, so UI tests never message a Watch.
- A Watch launch argument that loads a sample workout, for screenshots and layout checks without a phone.

## Testing

- **Unit (Swift Testing, WorkoutCore):** snapshot building; current/next rule (out of order, skipped warm-up, left/right, drop sets, cardio, all done); overlay; every command, twice and out of order; latest-wins for values and ticks separately; late ticks after finish, both kinds of discard, and set deletion; untouched numbers never overwriting; stale rest changes; rest start from a past tick; which device alerts, for every row and exception in the alert section; saving and loading.
- **Link logic** is tested against a fake connection (deliver, lose, delay, duplicate), including "ten ticks offline, then reconnect".
- **Phone:** all existing unit and UI tests still pass, apart from the `nextUpLabel` tests changed above.
- **Simulator, manual:** paired iPhone 17e + SE 3 (44 mm), then the 40 mm for layout. Tick each way, edit each way, change and skip a rest, quit and reopen each app mid-rest.

**Open technical check.** Whether the two simulator apps can talk is not yet known. A first throwaway test failed both with and without embedding, but on a freshly created pair and a badly overloaded Mac, so it proves nothing. Repeat it as the first task of the plan, at a time agreed with the user, and shut the simulators down afterwards:
1. If it works with separate installs, use that.
2. If only with embedding, turn embedding on locally for simulator builds and never commit it.
3. If neither works, check each app alone (sample workout on the Watch, fake connection in tests) and move the end-to-end check to the real-Watch list.

The design does not change in any of the three cases.

**Pending the real Watch**
- Spec §8: start Pull day, tick a set with the phone locked; the Watch counts down the planned rest and buzzes at zero.
- Ticked on the Watch: one buzz on the wrist, phone locked and unlocked. Ticked on the phone: the phone alerts if unlocked; if locked, the Watch does, once, with the Watch app open and closed.
- A Watch tick wakes the phone app when it is in the background and when it has been closed.
- Offline ticks arrive through the background queue with the Watch app asleep.
- Double Tap, Crown feel, wrist-down display, battery over a full session.

**Follow-up after the Watch is registered:** uncomment the embed line, run `xcodegen`, settle `WKRunsIndependentlyOfCompanionApp` for an embedded companion app, install through the iPhone, run the list above. The hand-off repeats these steps exactly.

## Left to the builder

File layout and names, the exact Watch Connectivity and SwiftUI calls (check Apple's docs, not memory), how saves are observed, spacing and font sizes, log messages.
