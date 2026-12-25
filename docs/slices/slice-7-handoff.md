# Slice 7 hand-off

Written 2026-12-25 for the coordinator session. Part B added 2026-12-26. **Part A (Lock Screen rest timer) is merged. Part B (Progress) is built on the branch `slice-7b-progress`, not merged.**

## Part A: Lock Screen rest timer

Design: `docs/superpowers/specs/2026-12-25-slice-7a-lock-screen-timer-design.md`. Plan: `docs/superpowers/plans/2026-12-25-slice-7a-lock-screen-timer.md`.
Merged to `main`: `a2fb213`.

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

- 567 unit tests pass (565 at the merge, 2 more with the rest-end fix below). All 16 UI tests passed on the iPhone 17e simulator at `12e0ff1`.
- **iPhone 13 (by the user):** installed over the existing app, and the user reports it works. Skip works on the locked phone and on the
  Watch, and "Rest over" arrives. Not tried with Apple's Workout app running.
- **Before the build,** with a throwaway version: the countdown ran on the locked iPhone and on the Watch. At zero both stayed on 0:00.

### Not checked

All are in README, "Manual test — slice 7, Lock Screen timer". The ones that matter most:

- **On the Watch during a rest:** what the final version shows, how fast changes arrive, and whether the card keeps
  taking the screen from Apple's Workout app.
- Exactly one "Rest over" with the Watch on, with it off, and with Apple's Workout app running.
- Swiping the card away, force-quit and reopen, Live Activities off, airplane mode, VoiceOver.
- A tap on the card while a dialog is open ("still in progress", "Delete this workout?"). The code can't see those dialogs, and what iOS
  then does is unknown.

### Known limits, for the backlog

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

### Fixed after the merge

- The card stayed on 0:00 when a rest ended with the app open but the workout screen closed: only that screen cleared an ended rest.
  `WorkoutCardController` now plans one refresh for the end of the rest.

### Installing

The iPhone's USB connection to the work Mac dropped several times and installs failed midway. Trying again until one went through worked.

## Part B: Progress

Design: `docs/superpowers/specs/2026-12-26-slice-7b-progress-design.md`. Plan: `docs/superpowers/plans/2026-12-26-slice-7b-progress.md`.

### What was built

- **The Progress tab:** the last workout with its new records, "Since last month", workouts per week for 8 weeks, and links to
  "All exercises" and "Body weight".
- **All exercises:** a chip per plan day, and each exercise's best. **One exercise:** the best, a chart with two buttons, and every time it was done.
- **Body weight:** the latest, a chart from two entries on, and a list. Add, correct and delete, with an optional waist.
- The numbers come from WorkoutCore (`Progress/`), as plain values. The screens hold no saved models, so a deletion elsewhere can't crash them.
- No data-model change (`BodyMetric` was there already) and no new dependency: Swift Charts is Apple's.

### The user's decisions

- Clean screens, and nothing that needs explaining. The Strength line has no scale, and its estimate is never shown or spoken.
- "Last workout first", with "Since last month" below it.
- Dates from another year show their year, in Progress and in History (asked for while building).

### Checked

- 646 unit tests pass.
- All 18 UI tests pass on an iPhone 17e simulator (iOS 27.3, 26 Dec 2026), two of them new for Progress.
- Installed on the iPhone 13 on 26 Dec 2026, over the earlier version.

### Not checked

- **The user hasn't checked the screens on the iPhone yet.** The list is in README, "Manual test — slice 7, Progress". The ones that matter most: the numbers
  match History, scrolling when the drag starts on a chart, tapping a chart point, and swiping a body weight away.

### Decisions made while building

- "All exercises" is hidden while it would have nothing to list (no plan, and only cardio done).
- Both charts show the latest 30 entries; the lists show all. The body weight chart can't be tapped: its values are in the list right below.
- A plan day with only cardio gets no chip in "All exercises".
- Labels under a chart get a year only when the chart covers a year or more.
- A comma and a point both work as the decimal mark in the body weight form.
- A Muse file opened, or the Lock Screen card tapped, while the body weight form is open never closes the form. The file opens afterwards.
