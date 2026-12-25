# Slice 5 brief: Exercise demos

From the coordinator session, 2026-12-25. You are the worker for this slice. Read this brief, then `CLAUDE.md`, `docs/roadmap.md` and `docs/spec.md` (§0, §4 item 4, §6, §7 slice 5, §8 last two checks).

## Goal

The user is never unsure what an exercise is. One tap on an exercise opens a demo sheet: a sharp looping video, the target muscles and 2–3 form cues. It works offline. Where there is no good clip, the sheet shows a placeholder with the muscles and cues.

## Blockers

Nothing stops the sheet from being built. **The clips are the open question:** which ones are good enough is the user's call, so settle it early (see "The clips" and "Decisions").

## The clips (checked 2026-12-25 against wger's public API)

- **Fewer exact matches than the spec says.** Spec §6 counts wger videos for 22 of the 36 exercises. Using the wger entries we already take thumbnails from (`data/exercise-images.json`), **14** have a video.
- **About 12 more have a likely match under another wger entry.** These were matched by name only; nobody has watched them:

  | Exercise | wger entry to look at |
  |---|---|
  | Lat Pulldown | Lat Pull Down (Straight Back); Plate-Loaded Lat Pulldown |
  | Machine Reverse Fly | Pec deck rear delt fly |
  | Dumbbell Hammer Curl | Hammer Curls |
  | Cable Rope Face Pull | Facepull |
  | Machine Chest Press | Flat Machine Press |
  | Cable Rope Triceps Pushdown | Tricep Rope Pushdowns |
  | Cable Overhead Triceps Extension | Overhead Cable Tricep Extension |
  | Low-to-High Cable Fly | Low Pulley Cable Fly; Cable Fly Upper Chest |
  | Machine Hack Squat | Hack Squats; Leg Press on Hackenschmidt Machine |
  | Lying Leg Curl | Leg Curls (laying) |
  | Machine Seated Calf Raise | Sitting Calf Raises |
  | Machine Lateral Raise | Machine Side Lateral Raises |

- **About 10 have nothing obvious:** Single-Arm Cable Lat Pulldown, Chest-Supported Dumbbell Row, Incline Dumbbell Curl, High Cable Kneeling Crunch, Pec Deck Fly, Hanging Leg Raises, Seated Leg Extension, Dumbbell Concentration Curls, Cable Wood Chop, Treadmill Incline Walk.
- **What they are:** phone footage from a real gym, with other people in the background. The 14 exact matches are all 1920×1080 H.264, 9–35 s and 3–23 MB each, licensed CC BY-SA 4.0, author "Goulart".
- **Quality is mixed.** One frame from each of four clips was viewed: lat pulldown and machine lateral raise were clear; rope pushdown was tightly cropped; hack squat was blurry with the head out of frame. Nobody has watched a whole clip. Every clip needs trimming to a clean loop and checking that it shows the right exercise.
- **Conversion needs no new tool.** macOS's built-in `avconvert` trims and converts to HEVC (tested). Its `PresetHEVC1920x1080` made a 4 s clip of **7 MB**, which is bigger than the original's rate, so 36 such loops would add roughly 250 MB. If that's too big, a small Swift script using `AVAssetWriter` can set the bitrate. `ffmpeg` isn't installed; ask before adding it. Never trade visible quality for size without the user's say.

## What exists (checked against the code on `19a0220`)

- **Baseline:** `swift test` in `Packages/WorkoutCore` passes, 501 tests. The 2b hand-off reports 10 of 10 UI tests passing.
- **Data:** all 36 exercises in `plan.json` have form cues and muscles. `Exercise.demoVideoName` exists but is never set or read by the app; plan imports deliberately leave it alone. Exercises that came only from a history import have no cues, so the sheet must cope with none.
- **Thumbnails, the pattern to copy:** `ExerciseImage` finds a bundled file from the exercise's name through `ExerciseSlug`. `scripts/fetch-exercise-images.sh` downloads into a git-ignored folder using a mapping file, and writes the credits into `DATA_SOURCES.md`. `project.yml` bundles the folder as optional, so the build works without it.
- **Where an exercise appears:** `ExerciseRow` (day screen), `ExerciseBlockView` and `FoldedExerciseRow` (active workout), `ExercisePickerSheet`, the plan editor (`App/Plan/Editor/`), and History (`App/History/`).
- **No video code exists yet** (no AVKit or AVFoundation).

## Traps found in the code and docs

1. **Auto-lock.** `AVPlayer` has `preventsDisplaySleepDuringVideoPlayback`; Apple documents the same property as on by default in iOS for a sibling class. The user ruled that the phone must auto-lock during a workout, so set it to `false` and check on the phone that it still locks with a demo open.
2. **The user's music.** Opening a demo must not stop or lower audio from another app. Strip the sound when converting, mute the player, and check on the phone with music playing.
3. **Existing taps.** `FoldedExerciseRow` is already one big button (fold/unfold). `ExerciseRow` merges its contents into one VoiceOver element, so a new button inside it would be hard to reach. The picker's row tap picks the exercise.
4. **Which clip belongs to which exercise.** Filling in `demoVideoName` would mean updating data already on the phone. Looking the clip up by slug, like the thumbnails, needs no stored data. Weigh both in the design.
5. **Rest timer.** The sheet can open in the middle of a rest. The rest bar and the "Rest over" alert must carry on as normal.
6. **Memory.** One player at a time, released on close. Spec §8 asks for no growth after opening and closing 20 demos.

## Decisions the user still has to make (brainstorm these; don't assume)

- **Which clips are good enough?** Show the user the candidates and let them accept or reject each one. Should a rejected or missing exercise get a placeholder now and the user's own recording later?
- **Own recordings:** will the user film the missing ones? If so, make adding a clip a simple step (drop a file in a folder, run a script) and write it down. Filming must not hold up the slice.
- **Where the clips live:** git-ignored and fetched by a script, like the thumbnails (suggested), or committed? The repo is public. CC BY-SA allows sharing with credit, but the size stays in git history for good. The user's own recordings should stay out of the repo unless they say otherwise.
- **App size:** how many MB of demos is acceptable?
- **Where the tap works:** the name, the thumbnail, a ▶ button? On which of the screens above?
- **Credits:** where the app shows the clip's author and licence (CC BY-SA asks for credit), as well as `DATA_SOURCES.md`.

## Constraints and lessons from earlier slices

- **Rules:** everything in `CLAUDE.md`. In particular: Apple frameworks first and ask before any dependency; xcodegen only, never the `.pbxproj`; explain things in plain terms (the user is new to Swift); a manual test note for UI.
- **Licences:** use only openly licensed clips or the user's own. Never use the Workout Dashboard's clips (spec §6). Record each clip's source, author and licence in `DATA_SOURCES.md`, and note that it was trimmed and converted.
- **Downloads are untrusted files:** save them in their own folder, and keep scripts elsewhere.
- **Work location:** this folder, on a branch `slice-5-demos`, not a separate worktree. Git-ignored files the build needs exist only here.
- **Real data:** the iPhone holds the user's real plan and history. UI tests use `-uiTestInMemory`.
- **Deleted models:** any view that takes a model must guard with `isAlive` (`App/Workout/PersistentModel+Alive.swift`). An exercise can be removed or replaced while its sheet is open.
- **No data-model change is expected.** If one turns out to be needed, ask first: it needs a new schema version and a tested migration.
- **Simulators slow this Mac down.** Agree a time with the user before booting one, and shut it down straight after. Compile with a `generic/platform=...` destination when no running app is needed. Don't copy anything on the Mac while the import UI test runs; it probably reads the shared clipboard.
- **iPhone:** install, run and read logs through the Xcode MCP: `XcodeOpenWorkspace`, `XcodeSwitchRunDestination` to the user's iPhone, `RunProject`, `GetConsoleOutput`. Judge clip quality, memory and auto-lock on the iPhone 13, not in the simulator. Ask the user for phone screenshots.
- **Don't change:** Watch embedding stays off in `project.yml`.
- **Commits:** end with the attribution lines the session's own instructions give.

## Process and skills (use them)

1. `superpowers:brainstorming`: the decisions above, clips first; design doc in `docs/superpowers/specs/`.
2. `superpowers:writing-plans`: plan in `docs/superpowers/plans/`.
3. `superpowers:subagent-driven-development`: a reviewer after every task, then a whole-branch review at the end.
4. Project skills, while writing and reviewing: **swiftui-pro** (sheet, wrapping the player), **swift-concurrency-pro** (player loading and clean-up), **swift-testing-pro**; **swiftdata-pro** only if stored data is touched. None of them is a video skill, so use Apple's docs for that.
5. Apple docs (`DocumentationSearch`) or Context7 for `AVPlayer`, `AVPlayerLooper`, `AVPlayerLayer` and audio sessions. Don't rely on memory.
6. `superpowers:systematic-debugging` for any bug.
7. `superpowers:finishing-a-development-branch`: merge to `main`, and ask before pushing.

## Done means

- Every plan exercise opens a demo sheet in one tap, in airplane mode: a sharp loop where the user accepted a clip, otherwise the placeholder, always with muscles and cues.
- On the iPhone 13: memory stays low with a demo open during a workout and doesn't grow after 20 opens and closes; the phone still auto-locks; music keeps playing; a running rest is unaffected.
- The app still builds without the clips folder.
- `DATA_SOURCES.md` credits every clip, and the README explains how to fetch or add clips and has a manual test note.
- Clip lookup and any other logic has unit tests; unit and UI tests pass.
- `docs/spec.md` §6 and §7 match what was built, including the real number of clips.
- Merged to `main`, with `docs/slices/slice-5-handoff.md` written (see `docs/roadmap.md`). It lists which exercises still need a clip.

## Out of scope (don't pull in)

- HealthKit (6), progress screens and the Live Activity (7), the Muse connector (8).
- Demos on the Watch.
- Streaming clips from the internet, or any online storage.
- Editing form cues or creating exercises.
- The backlog in `docs/roadmap.md`, unless the user asks.
