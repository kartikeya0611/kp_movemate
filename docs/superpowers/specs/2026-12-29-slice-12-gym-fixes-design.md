# Slice 12 design: gym fixes

Written 2026-12-29. Status: approved by the user on 2026-12-29. Brief: `docs/slices/slice-12-brief.md`.

Labels: **[user]** = the user decided it. **[call]** = the worker's choice, open to correction. Everything under "Left to the builder" is free.

## Why

The user trained with the app for the first time on 2026-12-29. The end of a rest left two notices on the Lock Screen that both named the next set. The treadmill had no countdown. On the Watch, with Apple's Workout app in front, looking anything up took 2 or 3 touches.

## Goals

1. The end of a rest gives **one** notice, naming the next set, heard or felt once.
2. A countdown for cardio, started from the row's minutes, with one notice at the end.
3. The Watch settings that need the fewest touches, written in the README.

**Not goals:** the new look (slice 13), a pause, an alarm that must be stopped, our own Watch workout session, new Watch app features, heart rate or distance.

**It has failed if** an alert is lost, comes twice in normal use, or comes late after the workout has ended; or if the app logs minutes the user didn't walk.

## Constraints

- $0, Apple frameworks only, works in airplane mode. No data-model change. The backup, what Muse reads, `WorkoutSnapshot` and the saved `restTimer` format stay as they are.
- Timer logic lives in WorkoutCore with unit tests. Saves stay on the main actor.
- The card is on screen for the whole workout; Skip is its only button. [user]
- Apple's Workout app keeps running in every session. [user]
- Small changes in `WorkoutApp.swift`, `RootView.swift`, `AppState.swift`, README and `docs/spec.md`: slice 10 changes them too.

## What the trial showed

A throwaway app, iPhone 13 and Apple Watch SE 3, 2026-12-29. The combination: a resting card ended with `dismissalPolicy: .after(end)`, plus a second card requested with `start: end` and its own alert.

| Check | Result |
|---|---|
| Locked phone, 20 s rest | One notice. Where the app was awake to log it, the new card came within about 1 s of the planned end. In most locked runs iOS had paused the app, so the log can't tell; the user noticed no delay |
| Skip tapped on the Lock Screen, on the already ended card | Works, twice. The app could start a new card from the button. No late alert was reported |
| +15 s | One alert at the new time, about 1 s late |
| App force-quit during the rest (simulator) | The swap still happened. On relaunch the cards were listed as `.ended` and `.pending`, later `.active` |
| Watch on the wrist | A tap at the end. The card sits under Apple's Workout app, with Skip |
| Old way | Two notices. The user doesn't want it back |
| App open on screen | A sound, no banner; the next set is in the notification list. Our rest bar is on screen then, so that is enough |
| Low Power Mode, locked | Works: the screen lights up, with a sound |
| Do Not Disturb or another Focus, locked | The card changes, but **no sound**. Apple's guidelines say an ordinary notification doesn't break through a Focus either, so today's app has the same limit. Accepted: the user never uses a Focus at the gym |
| **Not tested** | Our real small Watch layout on the wrist |

The phone vibrated in the trial; silent mode wasn't tested separately. The trial app has been removed from the phone.

## Approaches

1. **Swap the card at zero (chosen by the user).** As in the trial, with today's notification as the backup. Most work: two cards to track, and only one alert may be set.
2. **Keep one card plus the notification.** Smallest change, but still two notices.
3. **AlarmKit.** Hardest to miss, but it must be stopped by hand after every set, and is untested here.

## 1. One notice when a rest ends

### What the user sees

- **Resting:** the card is as today: countdown, next set, Skip.
- **At zero:** the card becomes **"Rest over"** in lime, then "50 kg × 10", then "Set 3 · Lat Pulldown". One sound, buzz or wrist tap. No notification beside it. [user: mockup B]
- It stays until the next set is ticked. If that set has no rest after it (a drop set, the left side), the card then shows plain "Next". [call]
- **After Skip** the card shows plain "Next", with no alert: the user ended the rest. [call]
- When every set is done, "Rest over" is followed by "All sets done". [call]
- Correcting the next set's numbers keeps "Rest over" and changes the numbers.

### One alert, never none

The end of a countdown is announced either by the **scheduled card** or by the **notification**, never by both on purpose. The order of steps makes sure a failure leaves an alert:

1. The countdown starts: the notification is scheduled at once, as today.
2. If the phone should announce this rest and the app may start cards, the scheduled card is requested, then the resting card, which is ended with `.after(end)`.
3. Only after both succeed is the notification cancelled.
4. When the pair must go while the countdown is still running, the notification is scheduled **first**, and then the cards are removed.

If the app dies between two steps, two alerts are possible, but not zero. The next launch puts it right.

The app uses the pair only if all of these are true. Otherwise it uses one normal card, plus the notification if the phone is the one to announce:

- `AlertPolicy` says the phone announces this rest. (A scheduled card must have an alert, so a rest the Watch announces can't use one.)
- Live Activities are allowed, and the app is on screen or running the card's Skip.
- At least 5 seconds are left. [call]

### What changes the pair

An ended card can't be changed, so each of these removes both cards and starts again:

| Event | With the app on screen | In the background |
|---|---|---|
| −15, +15 | New pair with the new end | Only possible from our Watch app: notification for the new end; no card until the app is next opened |
| Another set ticked | New pair | One normal card if there is one that can still be changed, otherwise none until the app is next opened. The announcing device follows `AlertPolicy` |
| Next set changes (edited, unticked, reordered) | New pair, same end. In the last 5 seconds the old pair stays, and its numbers are corrected at zero | Notification, as above. In the last 5 seconds the pair stays here too |
| Skip | One "Next" card | From the card's button: one "Next" card. From our Watch app: no card until the app is next opened |
| The announcing device changes mid-rest (our Watch app comes into or goes out of reach) | The pair stays as it is: two alerts are better than none [call] | The same |
| Finish, discard, workout deleted | No cards, no alert | The same; removing cards works in the background |

The background gaps only matter once our own Watch app is on the real Watch, which it isn't yet. The user knows and accepted this: after −15, +15, Skip or another tick from the Watch while the phone app is in the background, the phone may show no card until the app is opened.

The user hasn't been asked about these other cases with our Watch app; leaving them is the worker's decision. [call]

- A rest started on the Watch with the phone locked: the Watch gives the alert, and the phone's card stays on 0:00 until the app is opened.
- Our Watch app comes into reach mid-rest and then the next set is edited: the kept pair shows the old numbers until zero, because a scheduled card must have an alert and so can't be rebuilt silently.
- Our Watch app comes into reach mid-rest and a message to it then fails: two alerts are possible.

### Other cases

- **Relaunch during a countdown:** a pair that matches the saved countdown (same set, same end) is kept. Anything else is removed and set up again, with the notification first.
- **Relaunch after it ended:** the "Rest over" card is taken over as the normal card, and still says "Rest over".
- **The countdown card is swiped away:** the scheduled card stays, so the alert still comes. The system also removes the countdown card at zero; that must not count as a swipe.
- **The scheduled card is gone before the end** (Live Activities switched off, for example): as soon as the app notices, it schedules the notification.
- **An older version's card** is on screen after an update: it is removed or taken over without a crash.
- **The app is open at zero:** the rest bar flashes as today, and the card swaps behind it.

## 2. Cardio countdown

### What the user sees

- Under the first unticked cardio row there is a wide button, **"▶ Start 15 min"**, using that row's minutes. [user: mockup A] Without minutes the button is greyed out. It is not shown when editing a finished workout, or while that row's own countdown has ended and the row isn't ticked: starting it again by mistake would forget the finished walk. [call]
- Ticking the row without the countdown works as today.
- **While it runs:** the bar at the bottom of the workout screen shows "Walk 12:31", the exercise and speed, and one **Stop** button. The card shows 12:31, "Treadmill Walk" and "15 min · 5.5 km/h · 2%", without a button. The Start button is hidden. [user]
- **At the end:** one notice, "Walk done", with "15 min" and the exercise. Same loudness as a rest. The bar flashes "Walk done" and hides. The row is **not** ticked; the user does that. [user] The card says "Walk done" until the row is ticked. [call]
- **Stop** asks what to do: [user]
  - **Log 11 min:** puts 11 in the row, ticks it, ends the countdown.
  - **Keep walking:** nothing changes.
  - **Cancel the timer:** ends the countdown; the row stays at 15, unticked.
- **No pause.** [user]
- **Words:** "Walk" if the exercise's name contains "walk", otherwise "Cardio" ("Cardio done", "Keep going"). [call]

### Rules

- **Minutes to log** are the time since the start, rounded to the nearest whole minute, never more than the countdown's length. The number is fixed when the question opens. Under 30 seconds there is nothing to log, so only the other two choices appear. [call]
- If the countdown ends while the question is open, the question closes and the end is announced as usual. [call]
- **Ticking the row while its countdown runs asks the same question**, so 15 minutes are never logged quietly after 9. [call]
- **The minutes box is locked while the countdown runs.** Speed and incline can be changed. If the user walks on after the end, they type the real minutes and tick. [call]
- **One countdown at a time.** Starting a walk ends a running rest without an alert. A set ticked on the phone during a walk is logged, but starts no rest. [call]
- **Finish with an unticked walk asks about it**, whether the walk is still running or has ended: [user]
  - **Log 15 min and finish** (while it runs: the minutes so far, by the rule above): ticks the row, then finishes.
  - **Finish without the walk:** the row is dropped, as unticked rows are today.
  - **Keep going:** nothing changes, and a running countdown runs on.
  - It comes before "Nothing logged yet", because logging the walk makes the workout finishable. "Finish … and start …" asks the same.
  - Finished walks are kept until their row is ticked or deleted, or the workout ends, so there can be more than one. Each gets its own question, the finished ones first. "Finish without the walk" answers for that walk only; "Keep going" stops the whole thing. [call]
  - "An unticked walk" means its countdown was started and not cancelled. A cardio row that was never started is treated as today. [call]
- The countdown ends without an alert when its row is ticked elsewhere (the Watch), deleted, or its exercise is removed or replaced, and when the workout is finished or discarded.
- It survives a force-quit: it is saved like the rest, under its own key. One that ended while the app was closed shows as done.
- Decimal minutes work (7.5 counts down from 7:30). The button is greyed out above 240 minutes. [call]
- **It isn't sent to our Watch app.** The Watch app and its data stay unchanged; the card shows the walk on the wrist. If the Watch app starts a rest during a walk, the Watch announces it and the phone's card stays on the walk. [call]
- The end alert uses the same swap and the same "never none" order as a rest. A walk always starts with the app on screen, so the pair is the normal case.

## 3. The Watch

- The worker finds the best Live Activity settings from Apple's documentation and writes the exact choices in the README, saying plainly what stays as it is and what wasn't tried on the real Watch. The user changes the setting once; no comparing. [call]
- In the trial the time on the wrist was cut to "0…". The trial used the iPhone's large text. Our app has its own small layout for a 40 mm Watch; "Rest over", the walk and times like 14:32 must fit it.
- No new Watch app code.

## Structure

- **WorkoutCore, `Session/`:** a cardio countdown value and its controller (start, stop, restore, end), beside `RestTimer` and `RestController`. `RestTimer` isn't changed.
- **WorkoutCore, `Card/`:** `WorkoutCard` learns what is counting (rest or cardio) and what just ended. `WorkoutCardController` decides between the pair and one card, and does the steps in the order above. `WorkoutCardShowing` gains the pair.
- **App:** `ActivityCardPresenter` handles two activities. New bar for the walk, beside `RestBar`. `ExerciseBlockView` gets the button and `SetRowView` the lock and the question.
- **Widgets:** the "Rest over", walk and "Walk done" states, in both sizes.
- What the card must know after a relaunch (which countdown it belongs to) travels with the card. What just ended is saved on the phone.

## Tests

**Unit tests (Swift Testing), with fake cards and a fake notification center that record every call:**
- For every event in the tables: exactly one alert is set afterwards, or none after an end, and at no step is there none while a countdown runs.
- Every way a request can fail leaves the notification.
- Relaunch during and after a countdown, a mismatch, an old card, an old saved rest.
- Cardio: rounding, under 30 seconds, decimals, one at a time, row ticked or deleted, finish and discard.

**UI tests:** start, stop and log, cancel, ticking during the walk, the end of a very short walk, Finish with a running walk and with an ended one.

**Simulator:** pictures of every card state in both sizes; force-quit during a rest and a walk; a rest from the Watch simulator alerts once.

**On the iPhone:** no separate test session for the user. [user] After slice 10 is merged in, and with the user's OK, the worker installs the app. The user's next normal workout is the check. The hand-off lists the few things to notice: one notice after a rest, the walk's end, and the time being readable on the wrist. Everything else is checked by the worker on the simulators first.

## Documents

README: "Manual test — slice 12", the Watch settings, and the slice 7 list brought up to date. `docs/spec.md` §7. `docs/slices/slice-12-handoff.md`.

## Left to the builder

Type and method names, file splits, exact spacing and fonts within today's style, how "what just ended" is stored, and wording of error logs.
