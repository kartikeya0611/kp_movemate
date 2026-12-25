# Slice 7 hand-off

Written 2026-12-25 for the coordinator session. **Part A (Lock Screen rest timer) is merged. Part B (Progress) hasn't started**; its section will be added here.

## Part A: Lock Screen rest timer

Design: `docs/superpowers/specs/2026-12-25-slice-7a-lock-screen-timer-design.md`. Plan: `docs/superpowers/plans/2026-12-25-slice-7a-lock-screen-timer.md`.
Branch: `slice-7a-lock-screen-timer`.

### What shipped

- **A live card on the Lock Screen for the whole workout** (a Live Activity): the rest countdown, the next set and a Skip button; between
  rests only the next set. It also shows in the Watch's Smart Stack, without our Watch app.
- **It follows the workout by itself.** After every save and rest change the app compares the card with the workout and starts, updates
  or removes it. No screen has code for it.
- Tapping it opens the workout, unless another screen is in use.
- New target `WorkoutWidgets` (widget extension). It signs with the free team. No data-model change, no new dependency, no new capability.

### The user's decisions

- On screen for the whole workout, not only while resting.
- Skip is the only button. −15 and +15 stay in the app.
- It should stay for the whole workout. iOS always allows swiping it away, so the app puts it back the next time it is opened.
- The end of every rest must be heard or felt. That is still today's one "Rest over" notification; the card adds no alert.

### Checked

- 565 unit tests pass. All 16 UI tests passed on the iPhone 17e simulator at `5d0d746`.
- **iPhone 13 (by the user):** installed over the existing app, and the user reports it works. They gave no detail for each check, so most README boxes are still open.
- **Before the build,** with a throwaway version: the countdown ran on the locked iPhone and on the Watch. At zero both stayed on 0:00.

### Not checked

All are in README, "Manual test — slice 7, Lock Screen timer". The ones that matter most:

- **Skip on the locked phone.** Apple's pages disagree on whether it works without Face ID.
- **On the Watch during a rest:** what the final version shows, whether Skip works there, how fast changes arrive, and whether the card keeps
  taking the screen from Apple's Workout app. If Skip doesn't work there, the design says to remove it from the Watch layout.
- Exactly one "Rest over" with the Watch on, with it off, and with Apple's Workout app running.
- Swiping the card away, force-quit and reopen, Live Activities off, airplane mode, VoiceOver.
- A tap on the card while a dialog is open ("still in progress", "Delete this workout?"). The code can't see those dialogs, and what iOS
  then does is unknown.

### Known limits, for the backlog

- If a rest ends while the app is open but the workout screen is closed, the card stays on 0:00 until the next tick or the next time the app
  is opened. Fix: refresh the card once at the end of the rest while the app is running.
- If a rest ends with the phone locked, the card stays on 0:00 (iOS pauses the app).
- iOS stops updating the card after 8 hours. If Live Activities are then turned off and another workout is started, the old card can stay.
- The part that talks to iOS (`ActivityCardPresenter`) has no unit tests. The logic that drives it does.

### Before the Watch app goes on the real Watch

- **Skip on the card may reach the Watch late.** The app waits for the card, not for the message to the Watch (`WatchLink` waits 300 ms), so
  iOS may pause it first and the Watch could buzz for a skipped rest. It can't happen while the Watch app isn't installed.
- Decide whether the card should still show on the Watch next to our own app.

### Decisions made while building

- Changes made together (a tick and the rest it starts) are sent as one update.
- After a failed start, the app tries again the next time it is opened, not on every change.
- When a workout ends, every card is removed, including one iOS stopped updating after 8 hours.
- At launch, a card iOS stopped updating is left alone if its workout may still be unfinished: nothing could replace it in the background.

### Installing

The iPhone's USB connection to the work Mac dropped several times and installs failed midway. Trying again until one went through worked.
