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
