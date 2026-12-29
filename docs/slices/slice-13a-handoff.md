# Slice 13, part A hand-off: new look, muscle drawing, Plan tab

Written 2026-12-30 for the coordinator session. Branch: `slice-13a-look-and-plan`; not merged into `main` yet, nothing pushed.
Design: `docs/superpowers/specs/2026-12-30-slice-13-new-look-design.md`. Plan: `docs/superpowers/plans/2026-12-30-slice-13a-look-and-plan.md`.

**This part has run in the simulator only.** Nothing was installed on the iPhone.

## What was built

- **The look:** orange instead of lime, new dark surfaces, the system font in its condensed width.
- **The body drawing** (`data/body-drawing.json`, from MuscleMap, MIT) and our own list of what each exercise trains (`data/exercise-muscles.json`). Only main targets are lit; unknown names light nothing.
- **Plan tab, "This week":** the week row, the body (orange = trained this week, white outline = next), one card per day, and **Start** with the next day's name. No greeting, no "+", a **Muse** word button.
- **Calendar,** from the week row and from History.
- **Day screen:** both bodies with the day's muscles, the numbers, and a drawing and target words for each exercise.
- No stored field, no backup format change, no new dependency, nothing changed in `inbox/`.

## Still to come

- **Part B:** the other screens, the exercise sheet, History and Progress, the Lock Screen card, the Watch colours, the icons, and the animation for each set.
- **Part C:** the muscle map, the finish screen, the Plan animation, the skill for adding an exercise, and the final checks.
- Until then the body on Plan can't be tapped and finishing works as before.

## Tests

Run on 2026-12-30.

| Tests | Result |
|---|---|
| Package | 1248 pass (1227 + 21) |
| Inbox | 58 pass |
| UI, iPhone 17e simulator | 54 run, all passed at once |
| Watch app, build for the simulator | succeeds |

## Pictures

- All 37 drawings were compared with the approved target pictures, by eye and by overlap: the same, except where the design says they differ (the treadmill walk lights nothing).
- Plan, calendar, Day and History were looked at beside the mockups at normal and largest text. With Reduce Motion a day slides in instead of the card growing into it.
- Differences from the pictures, all deliberate: exercise rows show sets, reps and rest in a line under the target words; the tab bar stays on the Day screen.
- VoiceOver labels are checked by tests; nobody has listened to them.

## Plan at the largest text with another workout unfinished

The Resume bar and the Start button are both pinned and take a little over a third of the screen. Between the title and them about 370 of 844 points still scroll, and everything can be reached, so they stay pinned. A swipe that starts on the two buttons doesn't scroll.

## Memory

Simulator (iPhone 17e), debug build, made-up data: three years of workouts, 625 in all. `footprint` in MB, this branch against `main`.

**With the data already saved on disk,** which is how the app is really used:

| Screen | `main` | Branch |
|---|---|---|
| Plan | 40 | 44 |
| A day | 50 | 51 |
| The day, scrolled | 53 | 53 |
| Calendar, six months back | none | 61 |
| History, 60 cards | 64 | 66 |

No screen is more than 4 MB higher.

**With the data made in the same launch** (`-uiTestInMemory -uiTestManyWorkouts`, the way the plan named) the branch is about 30 MB higher:

| Screen | `main` | Branch |
|---|---|---|
| Plan | 69 | 99 |
| A day | 74 | 107 |
| The day, scrolled | 75 | 108 |
| Calendar, six months back | none | 115 |
| History, 60 cards | 85 | 118 |

The difference is the made-up workouts themselves, not the screens: all 21,000 newly made records stay in memory on the branch. `main`'s old Plan tab asked for every finished workout, and that lets them go; a trial of the branch with the same question added went down to 35 MB on Plan. The new Plan tab asks only for this week. After a normal launch nothing is newly made, so it doesn't apply. It could after a restore, until the app is next started (not measured).

**Drawings are not drawn twice:** while scrolling the Day screen and going back and forth in the calendar, each small body was drawn once (16 drawings, 16 different ones).

## The first body drawing at launch

Reading the two files, working out the outlines and drawing the five day cards took 55 to 145 ms on the main thread (debug build, 9 launches, usually about 90 ms). It happens before the first screen appears and does not show as a delay, so it was left there. To check on the iPhone.

## Left open

- **For part B:** the header of a finished workout (date, start, length, volume) breaks badly at the largest text (it did before this slice); the "..." buttons on the workout screen are still orange.
- Small drawings show one side only, so Hack Squat and Leg Press don't show the glutes; the words beside them do.
- `CLAUDE.md` is not changed yet. Its "When adding an exercise" rule should also name `data/exercise-muscles.json` and `scripts/make-body-drawing.py`; the README already does.
- "Invalid frame dimension" is logged while typing in a set field. `main` logs it too, so it was left.
- A real iPhone check: speed of Plan at launch, and the orange in the gym's light (README, "Manual test — slice 13, part A").
