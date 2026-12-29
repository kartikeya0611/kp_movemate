# Data sources

## Plan and history

- `data/seed/plan.json`: written by Muse (the user's AI coach), 22 Dec 2026.
- `data/seed/history.json`: written by Muse from the user's MoveMate history. Personal data, git-ignored.

## Exercise thumbnails

The thumbnails are **for personal use only**. They live in `data/exercise-images/`, which is git-ignored, and are bundled into the app at build time. They are never committed, because this repository is public.

- **wger** (https://wger.de): each image's licence and author are as recorded by wger.
- **free-exercise-db** (https://github.com/yuhonas/free-exercise-db): the project's README says its images come from an upstream source and their licence is unconfirmed. The user accepted this for personal use (22 Dec 2026).

Regenerate the images and this table with `scripts/fetch-exercise-images.sh`.

<!-- images:start -->
| Exercise | Source | URL | Licence | Author |
|---|---|---|---|---|
| Lat Pulldown | wger | https://wger.de/media/exercise-images/158/0d51a0f2-622f-434b-beb8-1a003c54712a.png.400x400_q85.jpg | CC BY-SA 4.0 | Franpol |
| Single-Arm Cable Lat Pulldown | fedb | https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/One_Arm_Lat_Pulldown/0.jpg | Unconfirmed (see free-exercise-db README) | free-exercise-db |
| Chest-Supported Dumbbell Row | wger | https://wger.de/media/exercise-images/1283/e7262f70-7512-408a-8d00-4c499ef632fc.jpg.400x400_q85.jpg | CC BY-SA 4.0 | carlos3c |
| Straight-Arm Pulldown | wger | https://wger.de/media/exercise-images/1726/2e7e541b-5f55-405a-ae78-3e71b3f42db4.png.400x400_q85.jpg | CC BY-SA 4.0 | barry |
| Machine Reverse Fly | fedb | https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/Reverse_Machine_Flyes/0.jpg | Unconfirmed (see free-exercise-db README) | free-exercise-db |
| Incline Dumbbell Curl | wger | https://wger.de/media/exercise-images/204/f1dbf953-4f0c-4a92-8927-a06b932489b1.webp.400x400_q85.jpg | CC BY-SA 4.0 | gustavo5 |
| Dumbbell Hammer Curl | wger | https://wger.de/media/exercise-images/1567/0a8c155c-a48e-47e8-9df3-e39f025c6cad.png.400x400_q85.png | CC BY-SA 4.0 | Mariano_O |
| Cable Rope Face Pull | fedb | https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/Face_Pull/0.jpg | Unconfirmed (see free-exercise-db README) | free-exercise-db |
| High Cable Kneeling Crunch | fedb | https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/Cable_Crunch/0.jpg | Unconfirmed (see free-exercise-db README) | free-exercise-db |
| Dumbbell Incline Bench Press | wger | https://wger.de/media/exercise-images/16/Incline-press-1.png.400x400_q85.png | CC BY-SA 3.0 | Everkinetic |
| Machine Chest Press | wger | https://wger.de/media/exercise-images/129/b263c968-e067-4750-916a-d8758a7df23e.webp.400x400_q85.jpg | CC BY-SA 4.0 | roneydya |
| Pec Deck Fly | wger | https://wger.de/media/exercise-images/98/Butterfly-machine-2.png.400x400_q85.jpg | CC BY-SA 3.0 | Everkinetic |
| Cable Lateral Raise | wger | https://wger.de/media/exercise-images/349/9d969203-9cb6-4d47-9c31-fef53bfe1de5.png.400x400_q85.png | CC BY-SA 4.0 | philip |
| Cable Rope Triceps Pushdown | wger | https://wger.de/media/exercise-images/805/7a437824-e2cc-46e1-804a-674f0ea31d25.png.400x400_q85.png | CC BY-SA 4.0 | unknown |
| Cable Overhead Triceps Extension | fedb | https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/Cable_Rope_Overhead_Triceps_Extension/0.jpg | Unconfirmed (see free-exercise-db README) | free-exercise-db |
| Low-to-High Cable Fly | fedb | https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/Low_Cable_Crossover/0.jpg | Unconfirmed (see free-exercise-db README) | free-exercise-db |
| Hanging Leg Raises | fedb | https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/Hanging_Leg_Raise/0.jpg | Unconfirmed (see free-exercise-db README) | free-exercise-db |
| Machine Hack Squat | fedb | https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/Hack_Squat/0.jpg | Unconfirmed (see free-exercise-db README) | free-exercise-db |
| Leg Press | wger | https://wger.de/media/exercise-images/371/d2136f96-3a43-4d4c-9944-1919c4ca1ce1.webp.400x400_q85.png | CC BY-SA 4.0 | unknown |
| Smith Machine Hip Thrust | wger | https://wger.de/media/exercise-images/294/dadbda04-7720-4f0f-8dd6-2d6c919bf875.webp.400x400_q85.jpg | CC BY-SA 4.0 | gustavo5 |
| Seated Leg Extension | wger | https://wger.de/media/exercise-images/369/3f31c84f-a6d9-4476-924e-c3766f006798.webp.400x400_q85.jpg | CC BY-SA 4.0 | gustavo5 |
| Lying Leg Curl | wger | https://wger.de/media/exercise-images/364/b318dde9-f5f2-489f-940a-cd864affb9e3.png.400x400_q85.png | CC BY-SA 4.0 | Franpol |
| Machine Seated Calf Raise | fedb | https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/Seated_Calf_Raise/0.jpg | Unconfirmed (see free-exercise-db README) | free-exercise-db |
| Machine Hip Abduction (Seated) | wger | https://wger.de/media/exercise-images/1748/923a3ff7-c269-49bd-9f03-697151a40f06.jpg.400x400_q85.jpg | CC BY-SA 4.0 | unknown |
| Machine Hip Adduction (Seated) | wger | https://wger.de/media/exercise-images/12/4a42cc6f-648d-40cc-a72a-c49dd47e1667.webp.400x400_q85.png | CC BY-SA 4.0 | unknown |
| Dumbbell Standing Calf Raise | wger | https://wger.de/media/exercise-images/622/9a429bd0-afd3-4ad0-8043-e9beec901c81.jpeg.400x400_q85.jpg | CC BY-SA 4.0 | clafal |
| Pull-Up | wger | https://wger.de/media/exercise-images/475/b0554016-16fd-4dbe-be47-a2a17d16ae0e.jpg.400x400_q85.jpg | CC BY-SA 4.0 | Imobard |
| Cable Seated Row | wger | https://wger.de/media/exercise-images/1117/2555c4c3-a84d-47db-b83b-cbf721f12e45.png.400x400_q85.jpg | CC BY-SA 4.0 | Franpol |
| Cable Biceps Curl | wger | https://wger.de/media/exercise-images/129/Standing-biceps-curl-1.png.400x400_q85.png | CC BY-SA 3.0 | Everkinetic |
| Machine Shoulder Press | wger | https://wger.de/media/exercise-images/53/Shoulder-press-machine-2.png.400x400_q85.png | CC BY-SA 3.0 | wger.de |
| Machine Lateral Raise | wger | https://wger.de/media/exercise-images/1654/aa724a58-b3b5-4522-b278-1155416236a5.jpg.400x400_q85.jpg | CC BY-SA 4.0 | roneydya |
| Dumbbell Shrugs | wger | https://wger.de/media/exercise-images/151/Dumbbell-shrugs-2.png.400x400_q85.jpg | CC BY-SA 3.0 | Everkinetic |
| Preacher Curl (EZ Bar) | wger | https://wger.de/media/exercise-images/193/Preacher-curl-3-1.png.400x400_q85.png | CC BY-SA 3.0 | Everkinetic |
| Dumbbell Concentration Curls | fedb | https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/Concentration_Curls/0.jpg | Unconfirmed (see free-exercise-db README) | free-exercise-db |
| Cable Wood Chop | fedb | https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/Standing_Cable_Wood_Chop/0.jpg | Unconfirmed (see free-exercise-db README) | free-exercise-db |
| Treadmill Incline Walk | wger | https://wger.de/media/exercise-images/1615/7792295c-83b6-4ea8-9353-ce02f0ad2559.jpg.400x400_q85.jpg | CC BY-SA 4.0 | unknown |
<!-- images:end -->

## Exercise videos

Streamed from YouTube in its embedded player; never downloaded or stored. The IDs live in `data/exercise-guides.json`. Main channel: Renaissance Periodization (25 of 37), with gaps filled from OPEX Fitness (5), PureGym (4), Rob Morgan (1), VIVEHealthandFitness (1) and FIT.nl (1).

**How they were chosen (25 Dec 2026):** by title, channel, length, view count, HD and whether embedding is allowed, plus three still frames from each. **None was watched in full.** Views are as of that date.

| Exercise | Video | Channel | Length | Views |
|---|---|---|---|---|
| Lat Pulldown | [Normal Grip Pulldown](https://www.youtube.com/watch?v=EUIri47Epcg) | Renaissance Periodization | 14 s | 427,239 |
| Single-Arm Cable Lat Pulldown | [Single Arm Cable Lat Pulldown Machine](https://www.youtube.com/watch?v=HBC5s98wXko) | OPEX Fitness | 13 s | 343,287 |
| Chest-Supported Dumbbell Row | [How To Do An Incline Dumbbell Row](https://www.youtube.com/watch?v=Nx0TzjgsI-0) | PureGym | 15 s | 85,190 |
| Straight-Arm Pulldown | [Straight Arm Pulldown](https://www.youtube.com/watch?v=G9uNaXGTJ4w) | Renaissance Periodization | 12 s | 977,954 |
| Machine Reverse Fly | [Machine Reverse Flye](https://www.youtube.com/watch?v=5YK4bgzXDp0) | Renaissance Periodization | 13 s | 447,743 |
| Incline Dumbbell Curl | [Incline Dumbbell Curl](https://www.youtube.com/watch?v=aTYlqC_JacQ) | Renaissance Periodization | 16 s | 727,236 |
| Dumbbell Hammer Curl | [Hammer Curl](https://www.youtube.com/watch?v=XOEL4MgekYE) | Renaissance Periodization | 13 s | 229,848 |
| Cable Rope Face Pull | [Cable Rope Facepull](https://www.youtube.com/watch?v=-MODnZdnmAQ) | Renaissance Periodization | 11 s | 498,750 |
| High Cable Kneeling Crunch | [Rope Crunch](https://www.youtube.com/watch?v=6GMKPQVERzw) | Renaissance Periodization | 10 s | 536,378 |
| Dumbbell Incline Bench Press | [Incline Dumbbell Press](https://www.youtube.com/watch?v=5CECBjd7HLQ) | Renaissance Periodization | 12 s | 788,175 |
| Machine Chest Press | [Machine Chest Press](https://www.youtube.com/watch?v=NwzUje3z0qY) | Renaissance Periodization | 11 s | 432,478 |
| Pec Deck Fly | [Pec Deck Flye](https://www.youtube.com/watch?v=O-OBCfyh9Fw) | Renaissance Periodization | 12 s | 163,540 |
| Cable Lateral Raise | [Leaning Cable Lateral Raise](https://www.youtube.com/watch?v=lq7eLC30b9w) | Renaissance Periodization | 10 s | 823,641 |
| Cable Rope Triceps Pushdown | [Rope Pushdown](https://www.youtube.com/watch?v=-xa-6cQaZKY) | Renaissance Periodization | 12 s | 956,376 |
| Cable Overhead Triceps Extension | [Cable Overhead Triceps Extension](https://www.youtube.com/watch?v=1u18yJELsh0) | Renaissance Periodization | 12 s | 1,067,372 |
| Low-to-High Cable Fly | [Cable Underhand Flye](https://www.youtube.com/watch?v=e_8HLu59-to) | Renaissance Periodization | 13 s | 173,515 |
| Hanging Leg Raises | [Hanging Straight Leg Raise](https://www.youtube.com/watch?v=7FwGZ8qY5OU) | Renaissance Periodization | 9 s | 194,789 |
| Machine Hack Squat | [Hack Squat](https://www.youtube.com/watch?v=rYgNArpwE7E) | Renaissance Periodization | 14 s | 807,001 |
| Leg Press | [Leg Press](https://www.youtube.com/watch?v=yZmx_Ac3880) | Renaissance Periodization | 11 s | 469,410 |
| Smith Machine Hip Thrust | [Smith Machine Hip Thrust](https://www.youtube.com/watch?v=BakGsAociA4) | OPEX Fitness | 10 s | 26,682 |
| Seated Leg Extension | [Leg Extension](https://www.youtube.com/watch?v=m0FOpMEgero) | Renaissance Periodization | 11 s | 558,897 |
| Lying Leg Curl | [Lying Leg Curl](https://www.youtube.com/watch?v=n5WDXD_mpVY) | Renaissance Periodization | 13 s | 275,405 |
| Machine Seated Calf Raise | [Seated Calf Raise Machine](https://www.youtube.com/watch?v=2Q-HQ3mnePg) | OPEX Fitness | 12 s | 228,435 |
| Machine Hip Abduction (Seated) | [How To Use The Seated Hip Abductor (Outer Thigh)](https://www.youtube.com/watch?v=G_8LItOiZ0Q) | PureGym | 15 s | 518,216 |
| Machine Hip Adduction (Seated) | [How To Use The Seated Thigh Adduction (Hip Adduction) Machine](https://www.youtube.com/watch?v=CjAVezAggkI) | PureGym | 15 s | 502,152 |
| Dumbbell Standing Calf Raise | [Dumbbell Standing Calf Raise](https://www.youtube.com/watch?v=ADIDoYt_ko4) | OPEX Fitness | 13 s | 173,094 |
| Pull-Up | [Strict Pull Up - OPEX Exercise Library](https://www.youtube.com/watch?v=jgFel4wZl3I) | OPEX Fitness | 12 s | 91,216 |
| Cable Seated Row | [Seated Cable Row](https://www.youtube.com/watch?v=UCXxvVItLoM) | Renaissance Periodization | 17 s | 1,688,814 |
| Cable Biceps Curl | [Cable EZ Bar Curl](https://www.youtube.com/watch?v=opFVuRi_3b8) | Renaissance Periodization | 14 s | 376,010 |
| Machine Shoulder Press | [Machine Shoulder Press](https://www.youtube.com/watch?v=WvLMauqrnK8) | Renaissance Periodization | 13 s | 1,420,769 |
| Machine Lateral Raise | [Machine Lateral Raise](https://www.youtube.com/watch?v=0o07iGKUarI) | Renaissance Periodization | 12 s | 343,837 |
| Dumbbell Shrugs | [Dumbbell Shrug](https://www.youtube.com/watch?v=_t3lrPI6Ns4) | Renaissance Periodization | 10 s | 466,190 |
| Preacher Curl (EZ Bar) | [EZ Bar Preacher Curl](https://www.youtube.com/watch?v=sxA__DoLsgo) | Renaissance Periodization | 14 s | 250,377 |
| Dumbbell Concentration Curls | [How To Do Concentration Curls](https://www.youtube.com/watch?v=llD6MImgqe8) | PureGym | 22 s | 23,078 |
| Cable Wood Chop | [Cable Woodchop (High to Low) / Best Exercise for Core / Rotational Movement Patterns](https://www.youtube.com/watch?v=gcGNypjIQDo) | Rob Morgan | 35 s | 285,032 |
| Treadmill Incline Walk | [How to properly walk on incline on a treadmill](https://www.youtube.com/watch?v=9ccVxEvWtpA) | VIVEHealthandFitness | 44 s | 98,298 |
| Incline Press Machine (not in the seed plan) | [Incline machine chest press: train your upper chest \| technique and tips](https://www.youtube.com/watch?v=LiDArz1R2NU) | FIT.nl | 20 s | 10,584 |

## The body drawing

`data/body-drawing.json` comes from **MuscleMap** (https://github.com/Jsplice/MuscleMap), commit `170cfac` (15 September 2026), under the MIT licence (`data/body-drawing-LICENSE.txt`). Only the male front and back shapes are used, not its photo bodies. The exact source files are saved in `docs/superpowers/specs/slice-13-mockups/body-source/`.

**What was changed:** the source's own muscle names are partly wrong, so the shapes were matched to our parts by hand; the chest is cut into upper and lower and the biceps into long and short head by our own lines; shapes that belong to no part are drawn and never lit; and the colours are ours. `scripts/make-body-drawing.py` makes the file from the saved source files (`python3 scripts/make-body-drawing.py`); change the parts there, not in the file.

## What each exercise trains

`data/exercise-muscles.json` lists the main target of each exercise, never helper muscles. Each entry says how sure it is:

- **studied:** research shows it. The entry gives the source as a PubMed or PMC number, or an address. Mostly summaries were read, and several studies test a close relative of the exercise.
- **usual:** the usual gym advice, not confirmed by a study. For biceps and abs the user chose this knowingly.
- **choice:** our own decision (the treadmill walk lights nothing).

The table and the source numbers are also in `docs/superpowers/specs/2026-12-30-slice-13-new-look-design.md`, "Which part each exercise lights".
