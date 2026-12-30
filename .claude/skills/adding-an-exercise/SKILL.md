---
name: adding-an-exercise
description: Use when the user asks to add an exercise to the Workout app, when an exercise from Muse's plan isn't in data/exercise-muscles.json or lights the wrong or no muscles, has no tips or demo video, or when asked which muscle an exercise should light.
---

# Adding an exercise

An exercise is added as data: what it lights (`data/exercise-muscles.json`), and its tips and video (`data/exercise-guides.json`).
**A wrong muscle must never be lit.** Only the main target, never helpers, and never a guess from the name.

Until it has a row, the app lights what Muse's muscle names say, helpers included.
Don't edit `data/seed/`, the plan or history formats, or the app's code. The inbox isn't yours to read.

## Before you start

- **Name:** exactly as the app shows it (capitals and outer spaces don't matter). For one from Muse, ask the user if you don't have it.
- **Already there?** Search both files. A new name for a listed movement gets a row and a guide of its own, copied from that one (video too, if it still passes step 3). Tell the user, and skip the research.

## Steps

### 1. Find the main target

Search PubMed (muscle activity, and above all studies that measured muscle growth) and open what you cite.
`curl -s "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/esearch.fcgi?db=pubmed&term=split+squat"` (`+` for spaces, address in quotes), then the same with `efetch.fcgi?db=pubmed&rettype=abstract&retmode=text&id=N,N`.

Note for each source what it tested: this exercise or a relative, activity or growth, summary or full text.

### 2. Choose the parts

The valid parts are listed in `Packages/WorkoutCore/Sources/WorkoutCore/Body/BodyPart.swift`.
**Start from the closest row already in the list** (a split squat from `Leg Press`) and differ only for a reason you can name.

- Light the muscle or muscles the exercise is mainly for. A second one only if it is loaded as a main target too (leg press: quads and glutes), not because it helps.
- One part of a muscle only when studies show it clearly leads and other exercises cover the rest. Otherwise the whole muscle.
- "Glutes" is `mainGlutes` + `upperGlutes`. `sideGlutes` only when they are the target.
- **Biceps and abs:** the user chose the usual gym advice for which part, knowing studies don't confirm it. Follow it, as the rows in the list do, and mark `usual`.
- **Cardio:** `[]`, words `Cardio`, basis `choice`. The test `onlyTheWalkLightsNothing` then needs its name too.
- No part fits (neck, hip flexors): stop and ask. Don't light the nearest one.

`basis`: `studied` only if sources you opened support **these parts** (a close relative counts, as in the list: the same movement and the same target; in doubt, `usual`); it goes in `source` as `PubMed 12345678`, `PMC123` or a link. Otherwise `usual`, with `source` `""` (a test enforces both).
`words`: the parts in plain words, written like the rows already there.

**Studies often don't settle it:** none on this exercise, only a relative, or they disagree. Say so to the user in plain words.
**Ask before** changing a row for a choice they made (the biceps and ab parts, whole triceps for the rope pushdown), even if a study points the other way.

### 3. Pick and check a video

From the repo root:

```bash
python3 -I .claude/skills/adding-an-exercise/scripts/check-video.py search "EXERCISE Renaissance Periodization"
python3 -I .claude/skills/adding-an-exercise/scripts/check-video.py VIDEO_ID SCRATCH_FOLDER   # then look at the three stills
```

It must be: the same exercise and equipment (read the title **and** look at the stills), embeddable, status OK, HD (720 or more), short (under a minute), healthy views.
Channels already used come first: Renaissance Periodization, OPEX Fitness, PureGym.

Stills are not the whole video, so ask the user to play it once on the phone and check it against the tips.
If YouTube is blocked or nothing passes, leave `youtubeVideoID` out and say so. Never add an unchecked one, and don't work around a block.

### 4. Write the entries

- `data/exercise-muscles.json`: `{"exercise", "parts", "words", "basis", "source"}`, one line.
- `data/exercise-guides.json`: `{"exercise", "youtubeVideoID", "do": [2], "avoid": [2]}`. Tips researched, a few words each, about form you can see.
- In `Packages/WorkoutCore/Tests/WorkoutCoreTests/`: add the same name and parts to `approvedRows` in `MuscleTargetsTests.swift`, and raise the count of listed exercises (now 37) by one in its two places: `listed.count` and `approvedRows.count` there (and in the name `all37ExercisesArePinned`), and `list.exercises.count` in `BodyCropTests.swift`. Change no other number.
  Changing an existing row instead: update its `approvedRows` entry and leave the counts alone.
- `DATA_SOURCES.md`: a row in the video table, marked "(not in the seed plan)" like Incline Press Machine's, and the counts in the sentence above it. No video: no row, and those counts stay.

### 5. Draw it, look, test

```bash
swift .claude/skills/adding-an-exercise/scripts/render-target.swift "outerQuad,mainGlutes" SCRATCH_FOLDER/target.png
(cd Packages/WorkoutCore && swift build --build-tests && (swift test --skip-build --skip MuseExportTests & swift test --skip-build --filter MuseExportTests & wait))
```

Open the picture and check the orange is where you mean. The tests take a few minutes (10-minute timeout); read **both** results.
Timing tests (rest card, countdowns) can fail on a busy Mac: run those suites again on their own with `swift test --filter NAME`.
If `sidesOfTheListedExercises` fails on your row, the small drawing would show another side than its parts suggest: ask the user, don't edit the test to pass.

### 6. Show the user

The picture, then in plain words:

> **Name** lights **words**.
> How sure: what the studies tested and found, or "this is the usual gym advice, no study settles it".
> What I left unlit, and why.
> Tips: 2 do, 2 avoid. Video: title, channel, length, link.
> No small photo: its sheet and the plan editor show an equipment icon.

They can say no. It reaches the phone only with the next install (`renewing-the-iphone-app`, which needs the change merged to `main`). Commit when they ask.

## Common mistakes

| Mistake | Instead |
|---|---|
| Lighting every muscle a study found active | Only what the exercise is for |
| `studied` with a source that answers another question | Say what it tested; if it doesn't support the parts, `usual` |
| Citing a number from memory or from a search result's title | Open it first |
| Taking the video's title as proof | Look at the stills: machine, stance, grip |
