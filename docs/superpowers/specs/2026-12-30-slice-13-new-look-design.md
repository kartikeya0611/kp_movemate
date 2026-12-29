# Slice 13 design: the new look, the Plan tab and the muscle map

30 December 2026. Pictures: [slice-13-mockups](slice-13-mockups/README.md). Briefs: `docs/slices/slice-13-brief.md` and `slice-9-brief.md`; their traps and constraints still count.

Marks used below: **[user]** decided by the user, **[call]** a choice made for them that they can still change.

## Why

The user finds the app easy but sees no "wow". It should look like an app people would pay for and stay as easy as it is. The idea that carries it: **your body fills with colour as you train.**

**Goals**

1. One new look on every iPhone screen.
2. A Plan tab that shows what is done and what is next.
3. A body drawing that shows exactly which part each exercise trains, and what was trained this week.
4. Three animations built on that drawing.

**Not in this slice:** new exercises, exercise animations, secondary muscles, new exercise pictures, a light theme, streaks, reminders, planning future dates.

**It has failed if** a wrong muscle is ever lit, logging a set gets slower, a rest or walk alert changes, or any screen needs explaining.

**Limits:** iPhone 13, Apple frameworks only, no bundled fonts, $0, works in airplane mode, dark and portrait only. No stored field, no backup format change, no change to `inbox/worker.js` or to the plan and history file formats.

## Approaches

**The direction [user].** Four were shown: quiet log, big and bold, colour of the day, body first. The user chose **body first**.

**How the body is drawn [call].**

| Way | For | Against |
|---|---|---|
| **Shapes in a data file, drawn by SwiftUI (chosen)** | Sharp at any size, each part can be coloured and animated, tiny, no package | We write a small reader for the shapes |
| Finished pictures per muscle | Simple | Many files, can't animate, blurry when enlarged |
| A ready-made package | Less code | A dependency; its muscle names are partly wrong and it can't split the chest or biceps |

**Where targets come from [user].** Our own checked list wins. The alternatives were Muse's free text alone (too vague: "chest" for an incline press) and storing a target on each exercise (a new stored field and backup format).

## The look

| Name | Colour | For |
|---|---|---|
| Background | `#0D1014` | Every screen |
| Surface | `#181D24` | Cards and rows |
| Control | `#232B35`, raised `#2A323D` | Buttons and fields on a surface |
| Accent | `#FF6A3D` | Trained, ticked, the main button. Text on it is `#1A0700` |
| Warm text | `#FFB08F` | Target names, gains |
| Secondary text | `#9AA7B5` | Labels |
| Bright | `#E6EDF5` | "Next" outline, the Finish button |
| Body | `#232B35` figure, `#36414E` muscles; `#3A4654` and `#55636F` on a card | The drawing |

- **Orange replaces lime everywhere [call, told to the user].** The five coloured day gradients go.
- **Type:** the system font in its condensed width, using text styles so it follows the user's text size. Digits keep a fixed width.
- **Main button:** one full-width orange button per screen at most.
- **Destructive actions** keep the system red and always say what they do, because red and orange are close.
- **Exercise pictures [call]:** the muscle drawing replaces the photo in all lists. The photo stays only in the exercise sheet, where it is today. This also solves the two clashing photo styles. An exercise with no known target shows its equipment icon; cardio shows its own icon.
- **Watch app and both app icons** change from lime to orange. Nothing else changes on the Watch.
- **Words [call]:** where a picture and the app use different words, the app's words stay ("Do this", "Avoid this", "Previous", "new records"). Two change: the start buttons say "Start Legs" with the day's name, and day cards drop "Day 1 ·" on screen (VoiceOver still says it).
- **Nothing the app shows today is dropped** because a picture leaves it out, except what this document names. History cards still list every exercise and the MoveMate tag. Minutes stay rounded to 5, so the pictures' "62 min" becomes "60 min".
- Every remaining screen (Muse, Import, Backup, Welcome, Restore, plan editor, exercise picker, body weight) gets the same colours, type and cards, with its content and names unchanged.

## Plan tab

From top to bottom: title "This week" with the pencil and a **Muse** word button; a waiting Muse or backup line, if any; the week row; the body, front and back; the legend; the day cards; the start button.

- **Greeting, "Workouts" heading and "+" go.** Without "+", every new workout starts from a plan day. Old and imported workouts without a day still open and count everywhere.
- **Week row:** an orange tick under each date with a finished workout, today marked. Tapping it opens the calendar.
- **Body:** orange for muscles trained this week (Monday to Sunday), a white outline for the next day's muscles. A muscle that is both is orange with the outline. Tapping it opens the muscle map.
- **Day cards:** small body with the day's muscles (orange when done, otherwise white), name, and a tick (done this week), "Next", or nothing. Tapping one opens that day, where it can be started. Up to five share the width; more, or large text, scroll sideways.
- **Start button:** starts the next day at once, with its estimated minutes. If a workout of that same day is unfinished, the button says "Resume" and opens it, as on the Day screen today. If another one is unfinished, the existing question appears.

**Rules, in WorkoutCore with tests**

- A day is **done** when a finished workout linked to it started this week. Twice still counts once.
- **Next is the first day in plan order that isn't done this week [user].** Skipped days come back. So Pull and Legs done means Push is next.
- Each Monday starts again from the first day. With no history, next is the first day.
- When all are done, the screen says **"Week done"** and has no start button; any day can still be opened and started [call].
- A workout without a day never makes a day done. Its ticked date and its muscles do count.
- Order is `PlanImporter.inPlanOrder`. Renaming, removing, reordering or undoing changes the answer by itself, because nothing is stored.

## Other screens

- **Day:** both bodies with the whole day's muscles, exercises, sets and minutes, then one row per exercise with its drawing, target, sets, reps and rest, and the demo button. Muse's notes for the day and for each exercise, and the "per side" tag, stay.
- **Workout:** as today in behaviour. The open exercise shows a larger drawing and its target. Rest and walk bars fill from left to right as time passes.
- **Exercise sheet:** the small photo beside the name, video, main target with drawing, your best, do and avoid tips, and "Find on YouTube", all kept from today except the new target and best.
- **History:** each card gets a small body with that workout's muscles, front or back, whichever shows more. A calendar button joins the toolbar.
- **Calendar:** one month at a time, Monday first. A day with a workout is filled orange with the workout's name below; two or more say "2 done". Today has a ring. Tapping a day lists its workouts under the month, and tapping one opens it, with Edit working there as it does from History (that sheet belongs to the History tab today, so it must move). It goes from the month of the first workout to the current month [call].
- **Progress:** same content, plus a "Muscles" row that opens the muscle map (without the "2 of 5 days" in the picture).
- **Lock Screen card:** new colours and a thin progress line. Only the look changes. The small Watch layout must still fit 152 × 69.5 points; the line is left out there.

The calendar and the muscle map are pages inside the tab they were opened from. On the Plan tab they therefore count as "in the way" for Muse's plans, like an open day does now, and an arriving file closes them as it closes a day.

## Muscle map

- Front and back, with **This week** and **4 weeks**. Four weeks shows the average per week over this week and the three before.
- Three steps of orange: `#7A3D28` for 1–4 sets a week, `#BC5532` for 5–7, `#FF6A3D` for 8 or more. **These limits are for looks, not training advice [call].**
- Below: each muscle with its number of sets, most first, then "Not trained yet this week" or "Not trained in 4 weeks". Only muscles that the current plan trains can be listed there.
- **What counts:** ticked sets in finished workouts, without warm-ups. Left and right of the same set count as one. A set counts once for every muscle its exercise targets. Cardio counts for none.
- **Each part is coloured by its own sets; the list gives the whole muscle.** With 4 standing and 4 seated calf raise sets, both calf parts are dim and the list says "Calves 8", with "Upper 4, lower 4" below it. The list has no colour squares, unlike the picture, so the two can't disagree.
- Muscles and their parts: Chest (upper, lower), Front shoulder, Side shoulder, Rear shoulder, Biceps (long, short head), Triceps (long head, the rest), Forearms, Lats, Upper back, Upper traps, Lower back, Abs (upper, lower), Side abs, Quads (outer, inner, middle), Hamstrings, Glutes (main, upper, side), Inner thighs, Calves (upper, lower). A set that trains several parts of one muscle counts once for that muscle. These names are also used in the finish animation and by VoiceOver.

## Which part each exercise lights

**Only the main target is lit, never helper muscles.** One part of a muscle is lit when studies show it clearly leads and other exercises cover the rest; otherwise the whole muscle. For biceps and abs the user chose the usual gym advice, knowing studies don't confirm it.

| Exercise | Lights | Basis |
|---|---|---|
| Lat Pulldown, Single-Arm Cable Lat Pulldown, Pull-Up | Lats | studied |
| Straight-Arm Pulldown | Lats | usual |
| Chest-Supported Dumbbell Row, Cable Seated Row | Upper back, lats | studied |
| Machine Reverse Fly | Rear shoulder | studied |
| Cable Rope Face Pull | Rear shoulder, upper back | usual |
| Dumbbell Shrugs | Upper traps | studied |
| Incline Dumbbell Curl | Biceps long head | usual [user] |
| Preacher Curl (EZ Bar), Dumbbell Concentration Curls | Biceps short head | usual [user] |
| Cable Biceps Curl | Whole biceps | usual [user] |
| Dumbbell Hammer Curl | Whole biceps, upper forearm | usual |
| Dumbbell Incline Bench Press, Incline Press Machine | Upper chest | studied |
| Low-to-High Cable Fly | Upper chest | usual |
| Machine Chest Press, Pec Deck Fly | Whole chest | studied |
| Machine Shoulder Press | Front and side shoulder | studied |
| Cable Lateral Raise, Machine Lateral Raise | Side shoulder | studied |
| Cable Overhead Triceps Extension | Triceps long head | studied |
| Cable Rope Triceps Pushdown | Whole triceps | studied [user] |
| Machine Hack Squat, Leg Press | Outer and inner quads, glutes | studied |
| Seated Leg Extension | Middle quad | studied |
| Lying Leg Curl | Hamstrings | studied |
| Smith Machine Hip Thrust | Glutes | studied |
| Machine Hip Abduction (Seated) | Side and upper glutes | studied |
| Machine Hip Adduction (Seated) | Inner thighs | usual |
| Dumbbell Standing Calf Raise | Upper calf | studied |
| Machine Seated Calf Raise | Lower calf | studied |
| High Cable Kneeling Crunch | Upper abs | usual [user] |
| Hanging Leg Raises | Lower abs | usual [user] |
| Cable Wood Chop | Side abs | usual |
| Treadmill Incline Walk | Nothing (cardio) | choice |

**Sources for "studied"** (PubMed numbers; mostly summaries were read, and several test a close relative of the exercise): pull-ups 21068680, pulldown and row PMC449729, reverse fly 23302754, shrug 12774999, incline press 33049982 and 34644424, shoulder press and lateral raise 33312291, triceps 35819335, leg press and extension 41630124, squat depth 31230110, leg curl 33009197, hip thrust 37877099, hip abduction PMC3944285 and 35500965, calf raises 38156065. Chest press and pec deck: University of Wisconsin thesis, minds.wisc.edu/items/48f80f8d-09fb-4290-b552-3fc15d3a5f64.

**The list** is `data/exercise-muscles.json`: name, parts, the words shown, basis (`studied`, `usual` or `choice`) and source. It is bundled and found by name like `exercise-guides.json`, ignoring case and spaces. The basis isn't shown in the app.

**An exercise that isn't in the list** uses the muscles stored with it, translated by a table in WorkoutCore:

- All 20 names in the seed plan, plus common other words for them (for example "calves", "rhomboids", "lower back", "forearms", "front shoulder").
- "Traps" means upper traps; "glute medius" means side glutes; "brachioradialis" means upper forearm; "gastrocnemius" upper calf; "soleus" lower calf.
- Known names are lit and unknown ones ignored. If none is known, nothing is lit. **It never guesses from the exercise's name.**

## The drawing

From `Jsplice/MuscleMap` (MIT), commit `170cfac` (15 September 2026). The exact files the numbers below refer to are saved in `slice-13-mockups/body-source/`; use those, not a newer download. Only the male front and back shapes are used, not its photo bodies. Its licence goes into the repo and the source into `DATA_SOURCES.md`. The shapes go into `data/body-drawing.json`, already named by our parts, so the app never sees the source's names. Shapes use only move, line, curve and close.

**The source's own names are partly wrong**, so parts were matched by hand. Numbers are the shape's position in the source file, then the piece within it, both from 0. Front and back are the source's `MUSCLES` lists; both sides of the body are given.

| Part | Front | Back |
|---|---|---|
| Upper chest / lower chest | 2 and 3, split by our line | |
| Front shoulder | 4, 9 | |
| Side shoulder | 5, 10 | 3, 5 |
| Rear shoulder | | 2, 4 |
| Biceps long / short head | 6 and 11, split by our line; long is the outer half | |
| Upper forearm | 8.1, 13.0 | |
| Triceps long head / the rest | | 6.1, 8.0 / 6.0, 6.2, 8.1, 8.2 |
| Lats | | 14, 15 (all) |
| Upper back | | 11, 12 (all) |
| Upper traps | 0, 1 | 0, 1 |
| Lower back | | 16, 17 |
| Upper abs / lower abs | 15.2, 15.3, 16.0, 16.1 / 15.0, 15.1, 16.2, 16.3 | |
| Side abs | 14, 17 (all) | 18, 19 (all) |
| Outer quad | 18, 21 | |
| Inner quad | 19.0, 20.0 | |
| Middle quad | 19.2, 20.1 | |
| Hamstrings | | 26, 27 (all) |
| Main / upper / side glutes | | 20.0, 21.0 / 20.1, 21.1 / 20.2, 21.2 |
| Inner thighs | 26, 27 | 24, 25 |
| Upper calf | 24.2, 25.3 | 28.1, 28.3, 29.2, 29.3 |
| Lower calf | 24.1, 25.1 | 28.0, 29.0 |

"Glutes" (hip thrust, leg press, hack squat) means main and upper. Everything else, such as the kneecaps, shins, inner-thigh strips and rotator cuff, is drawn but **never lit**.

Split lines, in the drawing's 1024 × 1536 space, for the left half of the front picture and mirrored at x = 511.75: upper chest is above the curve from (512, 350) through control points (470, 352) and (420, 372) to (385, 405), then on to (340, 420). The biceps line goes from (347, 390) to (302, 556).

The shapes are kept apart from the screens, so slice 14 can reuse the figure.

## The three animations

All at the demo's half speed **[user]**. Times are the target, not exact to the frame.

1. **Finish.** The workout is saved first, exactly as now; the animation only follows. Then a full screen shows the body: each trained muscle fills from bottom to top in 0.85 s, the next starting after 0.65 s, with a light tap and the muscle's name. With many muscles they start closer together, so filling never takes longer than 4 s. Then "… done", time and sets, and any new bests counting up over 1 s. **A tap anywhere skips to the end.** "Done" leads to the Plan tab.
   - *Change from today:* finishing now opens the workout in History. The new screen has "See workout" under "Done" for that [call].
   - New bests follow the rules Progress already uses. With none, that card is left out. A cardio-only workout shows the summary without filling. Discarding shows nothing. A discard that turns into a finish, because a set arrived from the Watch, does show it.
2. **Each set.** Ticking a set moves the open exercise's drawing one step from grey to orange over 0.65 s: ticked rows out of all its rows. The last one gives one short flash. Unticking goes back a step. Sets ticked on the Watch count too.
3. **Plan.** The first time the Plan tab appears after finishing, the new muscles fill, then the white outline draws itself on the next day's muscles in 1.8 s. It plays once. If the app was closed in between, the screen simply shows the result; nothing is stored for this.

Also **[call]**: a tapped day card grows into the Day screen using the system's zoom, and the rest time pulses gently in its last 5 seconds.

- **Reduce Motion:** colours change without moving, and no zoom or pulse.
- Nothing runs continuously during a workout except the countdown that already does.
- The finish screen counts as "in the way" for Muse's plans and arriving files, which follow when it closes.

**"Finish Pull and start Push"** (the question when another workout is unfinished) skips the finish screen, so the new workout opens at once as today. The Plan animation still plays the next time Plan appears.

## Speed and memory

The user asked for this explicitly: the app must stay light and quick on an iPhone 13.

- Scrolling, ticking and typing feel as quick as before.
- Each small body is drawn once per look and reused, not redrawn while scrolling. The store of drawn bodies has a limit and is emptied when the phone runs low on memory.
- Muscle totals are worked out when a screen opens or workouts change, not on every redraw.
- Memory is measured before and after on Plan, a workout, History and the muscle map, and must not clearly go up. The numbers go into the hand-off.
- History, the calendar and the muscle map are tried with several years of made-up workouts.
- The last check is on the real iPhone. An animation that isn't smooth there is simplified or removed.

## Accessibility

- Never colour alone: ticks, "Next", numbers and names always say the same thing.
- VoiceOver reads a body as one sentence, such as "Trained this week: chest, side shoulder. Next: quads, glutes". Drawings in rows are hidden from it, because the target is written beside them.
- At the largest text sizes, rows stack and pages scroll; nothing is cut off.
- During the finish animation VoiceOver gets the summary at once.

## The skill

`.claude/skills/adding-an-exercise/`: when asked to add an exercise, or when a new one from Muse isn't in the list, Claude researches the main target and its source, adds it to the list by the rules above, adds 2 do and 2 avoid tips and a checked video, renders the muscle drawing to look at it, makes the movement drawing (below), and runs the tests. `CLAUDE.md` points to it.

**The movement drawing** (asked for by the user on 2026-12-30). A poor drawing confuses more than none, so an exercise is finished only when its drawing has passed these steps:

1. Read the exercise's own tips and at least one reliable description. Note the start, the finish, and what must stay still.
2. Choose the viewing angle for this exercise: the one that shows the working joint and the trained muscle best. Don't default to the side.
3. Draw start and finish with the shared figure, and only the equipment needed to recognise the exercise.
4. Look at pictures of the start, middle and finish, large and at list size. Compare them with every "do" and "avoid" tip: the drawing must show the "do" and never an "avoid". Lit muscles must match the list.
5. If it still isn't clear, change the angle or the poses. If that fails, leave the drawing out and tell the user; never ship a doubtful one.

The skill runs only when Claude works on the project, not inside the app.

## Building it

Three parts, each merged to `main` with all tests passing.

| Part | Branch | Contains |
|---|---|---|
| **A** | `slice-13a-look-and-plan` | Colours, type and shared parts; the drawing, the list and its rules; the Plan tab with done, next, calendar; the Day screen |
| **B** | `slice-13b-screens` | Workout, exercise sheet, History, Progress, Lock Screen card, all remaining screens, Watch colours, icons; the "each set" animation |
| **C** | `slice-13c-muscle-map` | Muscle map, finish screen, Plan animation, the skill, final checks |

The drawing and list move from C to A, because the Plan tab is built on them. Until C, the body on Plan can't be tapped, and finishing works as today.

**The "+" and the tests:** `CardioUITests` uses "Empty Workout" often, also in the middle of a test and while another workout is unfinished. A button with that name stays for tests only: it appears only with a launch argument that works together with `-uiTestInMemory`, and runs the same code. `WorkoutSession.startEmpty` stays.

**Tests**

- *Unit:* done and next (skipped, repeated, renamed, removed, reordered, new week, no history, no day, all done); set counting (warm-ups, both sides, two workouts in a day, four-week average, deleted exercise); calendar months and days; all 20 names, other words, unknown names and none; every exercise in the plan and the guides is in the list with valid parts and a source or basis; every part exists in the drawing; the kneecap and shin shapes belong to no part.
- *UI:* existing tests keep what they check; only the way there changes. In part A that is the "Workouts" heading and "Start Workout". In part C, every test that finishes a workout passes the new finish screen, and those that expect History go through "See workout". New ones: start the next day, open the calendar and a workout from it, finish and skip.
- *By eye:* simulator pictures beside the mockups, at normal and largest text, with Reduce Motion on and off. All 37 drawings are compared with the approved target pictures.
- *On the iPhone:* the user's normal gym workouts, with a short list of things to notice in the README.

**Documents:** README ("speech bubble" becomes "Muse", new manual test), `docs/spec.md` §7, `CLAUDE.md`, `DATA_SOURCES.md`, and the hand-off.

## Left to the builder

File layout and names, how shapes are cached, exact spacing within the mockups' look, and animation curves.
