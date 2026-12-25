# Workout (kp_movemate)

Personal iPhone + Apple Watch workout logger. SwiftUI + SwiftData, local-first, $0 to run.
Spec: `docs/spec.md`.

## Setup

1. Install the tools: Xcode 27, then `brew install xcodegen xcbeautify`.
2. Download the exercise thumbnails (personal use, git-ignored): `scripts/fetch-exercise-images.sh`
   (the app still builds without them and shows equipment icons instead).
   Likewise `data/seed/history.json` (Muse's past sessions, git-ignored) is bundled when it is present on the building Mac
   and loaded once on first launch; the app builds and runs fine without it.
3. Generate the Xcode project: `xcodegen` (run again after every change to `project.yml`).
4. Signing (once): add your Apple ID in Xcode → Settings → Accounts. Open `Workout.xcodeproj`,
   select the **Workout** target → Signing & Capabilities → Team → your Personal Team.
   Copy the 10-character ID that Xcode writes (`grep DEVELOPMENT_TEAM Workout.xcodeproj/project.pbxproj`)
   into `Local.xcconfig` (`cp Local.xcconfig.example Local.xcconfig` first), then run `xcodegen` again so it sticks.
   `Local.xcconfig` is git-ignored; never commit the Team ID.
5. Connect the iPhone, choose the **Workout** scheme and the iPhone, and press Run.
6. First install only: on the iPhone, Settings → General → VPN & Device Management → your Apple ID → Trust
   (and turn on Developer Mode if asked). Free signing expires after 7 days. To renew it at any time, tell Claude Code "renew the app"
   (or run `python3 .claude/skills/renewing-the-iphone-app/scripts/renew.py renew`). Never delete the app: that deletes your workouts.

## Importing from Muse

Ask Muse for your plan or workout history as JSON. Then either:

- copy the reply, and in the app tap the download-arrow button on the Plan tab, then **Paste**; or
- save the `.json` file and tap **Choose File** there, or share it to **Workout** from Files.

You always see what will change first. Nothing is saved until you tap **Import**.

- **Plan file:** each day in the file replaces that day. Days not in the file are kept, unless you turn on
  "Also remove these days" (past workouts stay in History).
- **History file:** adds past workouts and skips ones already imported. **Undo** on the Import screen removes
  what the last history import added.
- If a workout is open, the file waits until you finish or close it.
- Errors name the line and field, for example `Line 6, …targetSets: expected a whole number`.

## Tests

`cd Packages/WorkoutCore && swift test`

UI tests run with the **Workout** scheme (Product → Test in Xcode, or `test_sim` in XcodeBuildMCP). They launch the app with
`-uiTestInMemory`, which uses a throwaway in-memory store, so they never touch your real data.

## Manual test — slice 2

Do these on the iPhone 13 (tick each box):

- [ ] Log a full Pull session in airplane mode: every tick and edit is saved.
- [ ] Single-arm exercises show L and R rows; the rest countdown starts after R.
- [ ] Lock the phone during rest: the notification sounds when the rest ends.
- [ ] Kill the app mid-workout, reopen it: the Resume bar appears and your ticks are still there.
- [ ] Swap an exercise and remove another during a workout: the plan day itself is unchanged afterwards.
- [ ] In History, edit a finished workout (weight, date) and delete one.
- [ ] The week strip on the Plan screen shows a tick for the day you trained.
- [ ] Muse's history shows in History and prefills the PREVIOUS column and the starting weights.
- [ ] Set the text size to large (Settings → Accessibility → Display & Text Size → Larger Text): plan cards still read well.
- [ ] Installing over the existing slice 1 install keeps your plan (it upgrades without losing it).
- [ ] Remove an exercise with ticked sets (⋯ → Remove Exercise → Remove): it disappears, no crash.
- [ ] Swipe-delete a "1 L" row while typing in its "1 R" kg box: both rows go, no crash.
- [ ] Leave a workout unfinished, next day tap Start → "Finish … and start …": yesterday's workout is in History ending at its last ticked set, and today's starts.
- [ ] With the workout screen closed (on the Plan tab), let a rest run out: the "Rest over" banner shows.

### Polish (after slice 2)

- [ ] During a workout the phone auto-locks as usual, even with the workout screen open (this saves battery).
- [ ] ⋯ → Add Note on an exercise: the note shows under its name for today only; the plan day is unchanged.
- [ ] Mark set 2 of a 3-set exercise as a drop set: labels read "1, D, 2", and after ticking set 1 the rest bar says "next: Drop set · …".
- [ ] Finish one exercise (it closes and the next opens), then use Move Up/Down on another: it always moves past the next unfinished exercise.

**Focus modes:** a free Apple account can't use "time-sensitive" notifications, so a Focus (Sleep, Work…) can hold back
"Rest over". To let it through: Settings → Focus → your Focus → Apps → Add → Workout.

## Manual test — slice 2b

Do these on the iPhone 13 (tick each box). Edit Plan is the pencil button on the Plan tab; Edit Day is the pencil button on a day.

- [x] In airplane mode, change an exercise's sets and rest, close the app and reopen it: both changes are still there.
- [x] Reorder the days and the exercises in a day (press and hold a row, then drag): the new order shows on the plan screens, and the "Day N" numbers follow.
- [x] Add a day, add exercises to it and start a workout from it: the workout has those exercises and targets.
- [x] Delete a day that has logged workouts: the dialog gives the count, and the workouts are still in History.
- [ ] With a day's workout open (close its screen first), edit that day: the workout is unchanged; the next start uses the edits.
- [x] Rename a day to another day's name: the reason shows under the box, and leaving keeps the old name.
- [ ] After editing by hand, import a Muse plan: the preview lists the differences, and the import does what it says.
- [x] Type a new name for a day, then swipe the sheet down: the new name is kept.
- [ ] Open a Muse file while the editor is open: the banner says it is waiting. Do it again after typing a new day name: the name is kept.
- [x] Remove a day's last exercise: the editor and the day screen still work, and the day screen says "No exercises yet".
- [ ] Turn on VoiceOver, then set the largest text size: every control in the editor can be read and used.

## Exercise demos

Tap an exercise's picture (the one with the lime play mark) to see how to do it: 2 "Do this" tips, 2 "Avoid this" tips, a YouTube video and "Find on YouTube".
The tips are in the app and work offline. The video needs internet, and is streamed: nothing is saved on the phone.
An exercise with no guide shows Muse's form cues instead, with no video.

### Adding an exercise's tips and video

1. Add an entry to `data/exercise-guides.json`:
   - `exercise`: the exercise's name as in the plan (capitals and outer spaces don't matter)
   - `do` and `avoid`: exactly 2 short tips each, researched rather than guessed
   - `youtubeVideoID`: the 11 characters after `watch?v=` in the video's address
2. Choose a video that shows the same exercise with correct form, allows embedding, is HD and short, and has healthy views.
   Prefer the channels already used. Watch it once, and check that it agrees with the tips.
3. Add the video to the table in `DATA_SOURCES.md`.
4. Run `swift test` (see Tests). It checks that every exercise in `data/seed/plan.json` has 2 + 2 tips and a video ID.

### Manual test — slice 5

Do these on the iPhone 13.

- [x] Every video plays, shows the right exercise and agrees with its tips (all 37).
- [x] The sheet opens from the day screen, an open workout card, a closed exercise, Add Exercise, Replace Exercise, Edit Day and History. The picture with the play mark opens only the sheet; the rest of its row still does what it did before.
- [x] In airplane mode the tips show and the video says it needs internet. "Try again" works once back online.
- [ ] With music playing, open the sheet and play a video: the music keeps going.
- [x] The phone locks by itself after the video ends.
- [ ] It also does after a pause, and after the sheet closes.
- [x] Open the sheet during a rest: "Rest over" still arrives, and the rest bar is right after closing.
- [x] "Find on YouTube" opens the right search.
- [ ] It does so for an exercise with no guide too.
- [x] The YouTube logo on a playing video opens that video in YouTube.
- [ ] Scroll until less than half of the video area shows, then tap Play video: it moves fully into view.
- [ ] Open a Muse file from Files while the sheet is open on a day: the sheet closes and the import preview appears.
- [x] Memory (25 Dec 2026, 17 videos: passed, numbers in `docs/slices/slice-5-handoff.md`): in Xcode choose Open Developer Tool → Instruments → **Activity Monitor**, pick the iPhone and press Record.
  Watch **Workout** and the **com.apple.WebKit.WebContent** processes while you open, play and close a video 20 times.
  After closing, the number of WebContent processes and the memory of both level off instead of growing each time.
  (Xcode's own memory gauge isn't enough: it shows only Workout, and the video plays in the WebContent processes.)
- [ ] VoiceOver and the largest text size work on the sheet and the exercise pictures.

### Manual test — one open exercise

- [x] Starting a workout opens only the first exercise. Ticking its last set closes it and opens the next.
- [x] Tapping a closed exercise opens it and closes the other; what you typed and ticked is still there.
- [x] Close the workout screen mid-exercise and resume: the exercise you were doing is open.
- [x] Remove, Replace, Move Up/Down and Add Exercise behave with one exercise open.
- [ ] Editing a finished workout from History shows every exercise open.

## Lock Screen rest timer

During a workout a live card on the Lock Screen shows the rest countdown, the next set and a Skip button. It also appears in the
Watch's Smart Stack, without our Watch app. If it doesn't appear, check that Live Activities are on for Workout in the iPhone's Settings.
iOS lets you swipe it away; the app puts it back the next time you open it. The "Rest over" alert doesn't depend on it.

### Manual test — slice 7, Lock Screen timer

- [ ] Installing over the existing app keeps the plan and history.
- [x] Tick a set and lock the phone: the card shows the countdown and the right next set.
- [ ] Tap Skip on the locked phone: it changes to "Next" at once, the app doesn't open, and no "Rest over" comes later.
      (Skip works on the locked phone and on the Watch: user, 25 Dec 2026. Still to confirm: no "Rest over" comes later.)
- [ ] Let a rest run out with the phone locked: 0:00 with the next set, and exactly one "Rest over" that you hear or feel.
      Try it with the Watch on, with the Watch off, and with Apple's Workout app running on the Watch.
- [ ] Start a rest, leave the workout screen for another tab, and pull down Notification Centre as it ends: the countdown goes by itself.
- [ ] −15 and +15 in the app move the card's countdown.
- [ ] Tap the card (not Skip): the workout opens. With the plan editor open, the editor stays.
- [ ] Swipe the card away mid-workout, then open the app: it is back, with the right time.
- [ ] Finish a workout, discard one, and use "Finish … and start …": the old card goes each time.
- [ ] Force-quit the app mid-rest and reopen it: one card, with the right time.
- [ ] Turn Live Activities off for Workout in Settings: the workout works as before. Turn them on again afterwards.
- [ ] In airplane mode the card still works.
- [ ] On the Watch: the countdown and next set are readable and match the phone; Skip works; changes made on the phone arrive;
      the card doesn't keep taking the screen from Apple's Workout app.
- [ ] VoiceOver reads the card and the Skip button.

## Progress

The Progress tab shows what got better in the last workout and since last month, how often you train, and your best for every exercise.
Tap an exercise to see it over time. A record is a heavier set, or more reps at the same weight; exercises done without weight count total reps in one workout.
Warm-ups and sets without reps don't count.

**Body weight** is at the bottom of the tab: + adds an entry (the waist is optional), tapping one corrects it, and swiping it left deletes it.

All of it is worked out on the phone from what you logged, and works offline.

### Manual test — slice 7, Progress

- [ ] Installing over the existing app keeps the plan and history.
- [ ] The last workout, its records and the best sets match History.
- [ ] Edit a workout in History, then delete one: Progress follows both times.
- [ ] Pull-ups done without weight show total reps in one workout.
- [ ] Finish a workout: Progress shows it when you go there.
- [ ] On an exercise done at least twice, tap a point on the chart: the nearest one is picked, and its date and set show below.
- [ ] Scroll the exercise and body weight screens with the drag starting on the chart: they scroll.
- [ ] In Progress and History, dates from another year show their year; this year's don't.
- [ ] Add a body weight, correct it, then delete it: the row on the tab follows, and says "Add" once there are none.
- [ ] Type a wrong weight (like 5): the accepted range shows under it and Save is off.
- [ ] Open a Muse file from Files while the body weight form is open: the import opens after the form closes.
- [ ] In airplane mode all of it works.
- [ ] VoiceOver reads every card and chart, and never an estimated strength number.
- [ ] With the largest text size everything can be read and used.
- [ ] The tab opens without a pause.

## Apple Watch

The Watch app (`WorkoutWatch` scheme) shows the current set, the next set and the rest countdown. Start the workout on the iPhone,
then open Workout on the Watch. Tick on either device; the one you tick on sounds the end of the rest (a locked iPhone passes its alert to the Watch).
Out of the phone's reach the Watch keeps working and sends its ticks later.

It is **not yet embedded** in the iPhone app, because free signing needs the Watch registered first. Until then it only runs in the
Watch simulator. The steps to turn it on are in `docs/slices/slice-4-handoff.md`.

To see the screens without a phone, run the `WorkoutWatch` scheme with one of these launch arguments:
`-sampleWorkout`, `-sampleOneSided`, `-sampleBodyweight`, `-sampleCardio`, `-sampleLastSet`, `-sampleOffline`, `-sampleRest`, `-sampleRestEnding`,
`-sampleRestNextExercise`, `-sampleRestNoNext` or `-sampleRestOffline`.

### Manual test — slice 4, iPhone

- [x] Installing over the existing app keeps the plan and history.
- [x] Tick a set: the rest bar counts down, −15 / Skip / +15 work, and "Rest over" arrives with the phone locked.
- [x] With a workout open and untouched, the phone locks by itself as usual.

### Manual test — slice 4, Watch (needs the registered Watch)

- [ ] Tick a set on the phone, lock it, lower your wrist: exactly one buzz when the rest ends. Try with the Watch app open and closed.
- [ ] Tick a set on the Watch: one buzz on the wrist, with the phone locked and unlocked.
- [ ] Tick, edit, change the rest and finish on the phone: each shows on the Watch straight away.
- [ ] Tick on the Watch with the phone app in the background, then closed: the phone has the tick when you open it.
- [ ] Leave the phone behind, tick several sets, come back: they all arrive, with the right times.
- [ ] Pinch twice (Double Tap): it ticks the set, once.
- [ ] Turn the Crown on weight, reps and rest: it feels right and doesn't stutter.
- [ ] Do a full session: check the battery on both devices.
