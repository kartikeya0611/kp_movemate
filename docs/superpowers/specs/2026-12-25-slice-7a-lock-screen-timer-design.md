# Slice 7a, Lock Screen rest timer: design

Status: waiting for the user's approval. The layout and approach below were chosen by the user on 2026-12-25.

## Why

The phone locks itself during a workout and usually lies beside the user, or is further away while the Watch is near.
Today they must unlock it and open the app to see how much rest is left and what comes next.

## What the user sees

A Live Activity (a live card on the Lock Screen) is there for the whole workout.

| State | Shown |
|---|---|
| Resting | The countdown, the next set ("50 kg × 10", "Set 3 · Lat Pulldown") and a **Skip** button |
| Between rests | "Next" and the next set. No countdown, no button |
| Rest ran out with the phone locked | 0:00 with the next set, until that set is ticked or the app is opened (see "Limits") |
| Every set ticked | "All sets done" |
| Workout with no exercises yet | The workout's name |

- **Skip is the only button** (user's decision). −15 and +15 stay in the app; using them there moves the countdown on the card.
- Tapping the card anywhere else opens the workout. If another screen is in use (Import, plan editor, History edit), the app opens there and nothing is interrupted.
- It appears when a workout starts, and when the app is opened with a workout unfinished.
- It goes when the workout is finished, discarded or deleted.
- **It should stay for the whole workout** (user's decision). iOS always lets people swipe a Live Activity away and gives apps no way to
  prevent it, so the app puts it back: at once if the app is on screen, otherwise the next time it is opened. Ticking a set happens
  in the app, so a swiped-away card is back by the next set at the latest. iOS doesn't allow putting it back while the phone stays locked.
- **The end of every rest is announced with a sound or a buzz** (the user asked for this explicitly), by today's "Rest over" notification:
  on the phone while it is in use, or on the wrist when the phone is locked and the Watch is worn and connected.
  The card adds no alert of its own, so there is one alert and not two.

**On the Watch,** the same card appears in the Smart Stack without our Watch app: countdown, next set and Skip.
Skip is kept there only if it works on the user's Watch; Apple's guides don't clearly say. No set can be ticked from it.

**Dynamic Island** layouts must exist in code, but the iPhone 13 has none: countdown and a timer symbol only.

## Approaches

1. **On screen for the whole workout (chosen by the user).** iOS only lets an app that is open start a Live Activity, but a closed one
   can update it. So a rest started by a Watch tick with the phone locked still shows. Cost: it takes Lock Screen space throughout.
2. **Only while resting.** Emptier Lock Screen, but Watch ticks with the phone locked couldn't show it, and it would come and go
   with every set, which may interrupt Apple's Workout app on the Watch more often.

Three buttons (−15 / Skip / +15) were mocked up and turned down.

## Tested first (throwaway build, 2026-12-25)

- The free team signs a widget extension: Xcode made a 7-day profile for `io.github.kartikeya0611.workout.widgets` that includes the iPhone.
- The user saw it count down on the locked iPhone 13 and on the Watch.
- At zero both stayed on 0:00, by the user's report. The switch to a "Rest over" text through `staleDate` was not seen.
  There are no screenshots: the phone's USB connection kept dropping.

## How it's built

- **New target `WorkoutWidgets`** (widget extension) in `project.yml`, embedded in the iPhone app. The app's Info.plist gets
  `NSSupportsLiveActivities`. No App Group, push or other capability. Apple frameworks only.
- **What to show is decided in WorkoutCore,** as plain values with unit tests: from the workout and the rest to one of the states above.
  It reuses `SnapshotBuilder`, `SetQueue` and `QueuedSet`'s texts, so phone, Watch and card always name the same next set.
- **One class in the app owns the card.** After every save and every rest change it works out what should be shown, then starts, updates
  or ends the card to match. It needs no code at each place a workout ends, so none can be missed. Changes made together are sent as one
  update, and an unchanged state sends nothing.
- **`RestController.onChange` gets room for more than one listener,** so the Watch link keeps its updates.
- **Skip is a `LiveActivityIntent`,** run in the app's process and passed to `RestController`. If the rest has already run out it clears it
  without removing the "Rest over" notification that is due. It must not open the app.
- **Opening from a tap** uses a link. `onOpenURL` treats every link as a Muse file today, so it must tell the two apart.
- **At launch,** a card left over from a crash or force-quit is taken over if its workout is still unfinished, otherwise removed. Never two.
- **If the card can't start** (turned off in Settings, or an error), it is logged and the workout carries on. While turned off in Settings,
  nothing is tried. After an error it is tried again the next time the app is opened, not on every change.
- UI tests (`-uiTestInMemory`) never create a card. No data-model change.

## Limits

- When a rest runs out with the phone locked, iOS usually has the app paused, so the card can't change by itself. `staleDate` is still
  set to the end of the rest: if iOS redraws the card, Skip goes and 0:00 stays. Nothing depends on it.
- If the Watch loses the phone, the countdown runs on, but Skip and changes may arrive late or not at all.
- iOS removes the card's live updates after 8 hours.
- Ticking from the wrist needs our own Watch app, which waits for the Watch's registration.

## Checks

Unit tests: every state above; left/right, warm-up, bodyweight and cardio next sets; start, update, end and leave-alone decisions;
a swiped-away card coming back; leftovers at launch; both rest listeners called; Skip before and after zero.

On the iPhone 13 (manual list in the README):
- Tick a set and lock: countdown and next set. At zero: 0:00, and one "Rest over" alert that is heard or felt. Try it with the Watch on
  (also with Apple's Workout app running) and with the Watch off.
- Skip on the Lock Screen: goes to "Next" at once, the app doesn't open, and no "Rest over" arrives later.
- −15 and +15 in the app move the card's countdown.
- Swipe the card away mid-workout, then open the app: it is back, with the right time.
- Finish, discard, and finish-and-start-another: the old card goes.
- Force-quit mid-rest and reopen: one card, right time.
- Live Activities off in Settings: the workout works as before.
- Airplane mode.
- Watch: what shows during a rest, whether Skip works, how fast changes arrive, and whether it keeps taking the screen from Apple's Workout app.

## Not in this slice

−15 / +15 on the card, ticking sets from it, Home Screen widgets, Watch complications, and what to do about the card once our own Watch
app is installed too. Progress is Part B, with its own design.
