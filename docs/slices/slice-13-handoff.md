# Slice 13 hand-off: the new look, the Plan tab and the muscle map

Written 2026-12-30 for the next engineer or Claude session. Slice 9 is part of this slice.
Design: `docs/superpowers/specs/2026-12-30-slice-13-new-look-design.md` (pictures in `slice-13-mockups/` beside it). Plans: `docs/superpowers/plans/2026-12-30-slice-13a-look-and-plan.md`, `…-13b-screens.md`, `…-13c-muscle-map.md`. Part A's own hand-off, with its memory numbers: `docs/slices/slice-13a-handoff.md`.

**Merged into `main`, pushed to GitHub, and installed on the iPhone on 2026-12-30 (it opens; signing lasts until 2027-01-06). Everything else was checked in simulators, not on the iPhone.** The iPhone check is the user's normal use: README, "Manual test — slice 13".

No stored field, no backup format change, no new dependency, nothing changed in `inbox/` or in the plan and history file formats.

## What was built

**Part A: look and Plan**
- Orange instead of lime, dark surfaces, the system font in its condensed width.
- The body drawing (from MuscleMap, MIT) and our list of what each exercise mainly trains. Only main targets are lit; unknown names light nothing.
- Plan tab: week row, body (orange = trained this week, white outline = next), day cards, Start. No "+", a **Muse** word button.
- Calendar (from the week row and History) and the new Day screen.

**Part B: the other screens**
- Workout: the drawing fills with each ticked set and flashes once when an exercise is finished; rest and walk bars fill with time; bigger touch areas.
- Exercise sheet: video, then main target and your best, then the tips. The photo stays only here.
- History with a small body per workout and month headings; a finished workout with both bodies.
- Progress, Lock Screen card (with a thin progress line), Muse, Import, Backup, plan editor and picker in the new look. Watch colours and both app icons orange.

**Part C: muscle map, finish, Plan animation, skill**
- Muscle map: sets per muscle and part, this week or the average a week over four, from the body on Plan and from "Muscles" on Progress.
- After Finish, the workout is saved as before, then a screen fills the trained muscles one by one, shows time, sets and new records, and offers "Done" (to Plan) and "See workout" (to History); a tap skips.
- The first time Plan appears afterwards, the newly trained muscles fill and the next day's outline draws itself, once, remembered only in memory.
- The skill for adding an exercise.

## Where the code is

| What | Where |
|---|---|
| Colours, shared buttons, dividers | `App/Theme.swift`, `App/AccentButton.swift`, `App/Hairline.swift` |
| Drawing shapes and the exercise list | `data/body-drawing.json` (made by `scripts/make-body-drawing.py`), `data/exercise-muscles.json` |
| Parts, targets, counting, fill timing, finish summary | `Packages/WorkoutCore/Sources/WorkoutCore/Body/` |
| Done, next, week, calendar | `Packages/WorkoutCore/Sources/WorkoutCore/Display/` (`PlanWeek.swift`, `CalendarMonth.swift`, `CalendarWeek.swift`) |
| What a workout's ticks look like | `Packages/WorkoutCore/Sources/WorkoutCore/Session/SetProgress.swift` |
| Drawing views | `App/Body/` |
| Plan tab, calendar, muscle map | `App/Plan/`, `App/Calendar/`, `App/Muscles/` |
| Workout screen | `App/Workout/` (`SetProgressPicture.swift`, `CountdownFill.swift`) |
| Exercise sheet, History, Progress | `App/Demo/` (`TargetCard.swift`), `App/History/` (`TrainedPartsCache.swift`), `App/Progress/` |
| Lock Screen card, Watch, icons | `Widgets/WorkoutCardView.swift`, `Watch/WatchTheme.swift`, `scripts/make-app-icon.swift` |
| Finish screen and Plan animation | `App/Finish/`, `App/Body/RisingMuscle.swift`, `App/Body/BodyMotion.swift`, `App/Plan/PlanWeekView.swift`, `App/Workout/AppState.swift` |

UI tests for the new screens are in `UITests/` (`PlanWeekUITests`, `PlanScreensUITests`, `CalendarUITests`, `MuscleMapUITests`, `FinishUITests`, `FinishRecordsUITests`). The button "Empty Workout" still exists for UI tests only, behind a launch argument.

## Choices made for the user

Any of these can be changed. "If wrong" is what a change costs.

**Plan, Day, calendar**
- Toolbar icons are white, as in the mockup. If wrong: one colour.
- With an unfinished workout of the next day, the Resume bar replaces the Start button on Plan. If wrong: a small layout change.
- The title sits on the buttons' row; "Week done" and, for VoiceOver, "nothing yet" are the wordings. If wrong: a few texts.
- Today with a workout shows the tick with a bright ring. If wrong: one view.
- A day without exercises shows no minutes, not an invented time. If wrong: one line.
- Day rows show sets, reps and rest under the target words, not at the right. If wrong: one row layout.
- The tab bar stays on the Day screen. If wrong: one modifier.
- A walk keeps its walking icon in the calendar; day titles there may take two lines. If wrong: one branch.

**The drawing**
- "Delt", "deltoid" and "shoulder" from Muse light all three shoulder parts. If wrong: three table words.
- Lower calf is lit on the back only: the two front pieces aren't the same muscle. If wrong: two table entries, the script and tests.
- The legs crop cuts a calf tip by less than a tenth of a pixel in a row picture. If wrong: one number.
- Thin parts get a thinner outline. If wrong: one number.
- Which side a small body shows counts muscles, not parts, and ignores forearms; a tie shows the front. So Legs shows its back and small drawings of Hack Squat and Leg Press don't show the glutes. If wrong: one function.
- The drawing's licence is kept in the repo, not inside the app (the app isn't distributed). If wrong: one bundled file.

**Workout, sheet, History, other screens**
- Finish is white in the workout, so each screen has one orange action. If wrong: one colour.
- Exercises not started are grey in closed rows, not orange as in the mockup. If wrong: one opacity rule.
- "Your best" for an exercise only done without weight is total reps ("24 reps"), as on Progress. If wrong: one text.
- Rest buttons are about 62 x 54 points, as in the mockup; each was wider before. If wrong: a width.
- The video failure message says "The tips below still work." If wrong: one word.
- The Lock Screen card's text stops growing at the xxxLarge size; larger text was cut off. If wrong: one modifier.
- The import preview has no drawings: its rows are lines of text about changes. If wrong: a drawing per line.
- Progress's last-workout card is a flat surface, since the gradient is gone. If wrong: one background.

**Muscle map, finish screen, skill**
- "4 weeks" says "Average sets a week". If wrong: one text.
- The finish screen counts sets as the workout screen does (warm-ups included, left and right once). Muscle counting leaves warm-ups out. If wrong: one line.
- The skill keeps its own two scripts (draw a target, check a video) in its folder. If wrong: moving two files.

**Process**
- Parts A, B and C were built and merged locally without waiting for approval, and the update goes over the installed app (never delete it). If wrong: a reinstall of the older build.
- Nothing was pushed until the user asked for it (2026-12-30).
- Part B was not reviewed and fully tested on its own; one final pass covers B and C. If wrong: a part B problem is found later.
- One sentence in `CLAUDE.md` now names `data/exercise-muscles.json`. If wrong: one line.
- With data made in the same launch, Plan used about 30 MB more than before; with saved data at most 4 MB more, which was accepted (part A hand-off). If wrong: one extra query on Plan.
- The drawing is read on the main thread at launch (55 to 145 ms in a debug build, part A). If wrong: a small change to load it in the background.

## Left out on purpose

- New exercises, and showing the movement (slice 14, `docs/slices/slice-14-movement-notes.md`).
- Helper (secondary) muscles, new exercise photos, a light theme, streaks, reminders, planning future dates.
- A "2 of 5 days" line on the Progress row for muscles, and the walk's grey body in the calendar picture.
- Muscle colour limits (1–4, 5–7, 8 or more) are for looks, not training advice.

## Changed after the slice

- 2026-12-30, asked for by the user: Plan's body uses the muscle map's three steps by sets, in warmer oranges (`App/Body/SetShade.swift`) that the map uses too. After a workout, Plan fills every part whose step went up, not only newly trained ones (`PlanWeek.added`). Day cards, History and the finish screen keep one orange.

## Open

To check on the iPhone:
- The fill after each tick: it cost about 85 ms more main-thread work per tick in the simulator, spread over 0.65 s.
- Launch speed of Plan, the orange in gym light, the Lock Screen card's line and Skip.
- A set ticked on the real Watch filling the phone's drawing (only the rule is tested).

Not seen or tried:
- VoiceOver was not listened to. The Dynamic Island, the Watch's Smart Stack and Always-On were not seen.
- No test: the muscle map or the finish screen's records when reading fails, a start that is blocked right after "Finish … and start …", and the alert when saving a finish fails.

Small points noted in review and not fixed when this was written:
- The Lock Screen line shows the system's faint track and is clipped at the corners.
- "Invalid frame dimension" is logged while typing in a set field; `main` logged it before this slice.
- Deleting an exercise that sets still point to, without having read them, can crash SwiftData. The app's own delete paths only delete unused exercises.
- Older than this slice: if saving throws in `WorkoutSession.finish`, nothing is rolled back, so the workout looks finished in memory while the alert says it failed.
- If the workout screen's `onDismiss` never came (never seen), the finish screen would stay empty until the app is left and opened again; `RootView` then completes the finish. After a Discard the same fault would leave a stale `pendingEnd`, as before this slice.
- Tapping "Next" evaluates the workout screen once per tap, as before this slice, because the focus state lives there.
- Plan's animation: if muscles are taken away while it moves, its timing shifts. It ends right.
- A Release build fails, before and after this slice, because `#Preview` code uses the debug-only `PreviewPlan`. The iPhone gets a debug build.

## Tests and measurements

Package: 1,316 tests passed. Inbox: 58 passed. UI: 70 of 70 passed, none skipped. The Watch app builds.

Memory (`footprint`, debug builds, iPhone 17e simulator, three years of made-up workouts already saved, one run each, against the commit before slice 13):

| Screen | Before | After |
|---|---|---|
| Plan | 42 MB | 38 MB |
| History, after 12 swipes | 56 MB | 55 MB |
| Day | 63 MB | 63 MB |
| Workout | 72 MB | 78 MB |
| Workout, one set ticked | 76 MB | 82 MB |
| Finish screen (after the workout) | not measured | 85 MB |
| Muscle map, this week / 4 weeks (opened from Plan) | new | 42 / 43 MB |

Launch until the app responds (`XCTApplicationLaunchMetric`, same data and builds, two runs of six launches each): 2.96 and 2.78 s before, 2.91 and 2.85 s after, so no difference. Only good for comparing: a test tool on a busy Mac adds to it, and the iPhone was not timed. Not a release build, because that one fails (see Open).

## Adding an exercise

Use the project skill `.claude/skills/adding-an-exercise/SKILL.md`: research the main target, add it to the muscle list and the guides with 2 "do" and 2 "avoid" tips and a checked video, draw it, run the package tests, show the user. An exercise without a row lights what Muse's muscle names say.
