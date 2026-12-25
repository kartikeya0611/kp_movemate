# Slice 5 brief: Exercise demos

From the coordinator session, 2026-12-25; rewritten the same day after the user chose YouTube over clips stored in the app. You are the worker for this slice. Read this brief, then `CLAUDE.md`, `docs/roadmap.md` and `docs/spec.md` (§0, §4 item 4, §6, §7 slice 5, §8 last three checks).

## Goal

The user is never unsure what an exercise is, or how to do it well. One tap on an exercise opens a sheet with:

1. **A YouTube video** for that exercise, played inside the app. It needs internet.
2. **"Do this":** 2 short tips.
3. **"Avoid this":** 2 common mistakes.
4. **A "Find on YouTube" button** that searches for the exercise by name.

The tips are stored in the app and work offline. Only the video needs internet.

## Decided by the user (2026-12-25; don't re-open)

- **YouTube is the video source**, streamed, including possible ads. No clips are stored in the app or the repo.
- **Exactly 2 "do" and 2 "avoid" tips** per exercise.
- **We choose the videos,** by view count and length, preferably all from one channel so they look consistent. Don't wait for the user to approve each one.
- **We write the tips.** Whenever a new version of the app adds an exercise, research it and add its tips and video.
- **"Find on YouTube"** is on every exercise's sheet.

## Blockers

- **None right now, but YouTube access on this Mac comes and goes.** On 2026-12-25 it was blocked by company policy, then became reachable the same day. Check once at the start. If it's blocked again, don't try to get round it: carry on building, and test playback on the iPhone, on mobile data or home Wi-Fi. The simulator uses this Mac's network.
- **Playback inside an app is untested.** Every video reports that embedding is allowed, but only the real player on the iPhone proves it. Try one video early, before building the rest of the sheet.

## What exists

- **Baseline (on `19a0220`):** `swift test` in `Packages/WorkoutCore` passes, 501 tests. The 2b hand-off reports 10 of 10 UI tests passing.
- **Tips: done.** `data/exercise-guides.json` has 2 "do" and 2 "avoid" tips for all 36 plan exercises. They were written from web research on 2026-12-25, mostly fitness sites, with general coaching knowledge filling gaps (for example, no source covered twisting in the single-arm pulldown). The file isn't bundled or read by the app yet.
- **Videos: chosen for all 36** (`youtubeVideoID` in the same file). See "The chosen videos" below.
- **Existing form cues:** `Exercise.formCues` holds 2 cues per plan exercise, from Muse, and plan imports can change them. Suggested rule: show the guide file's tips when the exercise is in it; otherwise show `formCues` under "Do this" and leave out "Avoid this". Two of Muse's cues were replaced in the guide because the research disagreed: "Squeeze shoulder blades" (Machine Reverse Fly) and "Hips mostly still" (Cable Wood Chop).
- **`Exercise.demoVideoName`** exists but nothing uses it. Leave it alone; removing it would need a data migration.
- **Thumbnails:** `ExerciseImage` finds a bundled file from the exercise's name through `ExerciseSlug`. Exercise names can't be edited in the app, and imports match them ignoring case and outer spaces (`NameKey`), so look guides up the same way.
- **Where an exercise appears:** `ExerciseRow` (day screen), `ExerciseBlockView` and `FoldedExerciseRow` (active workout), `ExercisePickerSheet`, the plan editor (`App/Plan/Editor/`), and History (`App/History/`).
- **No web view, video or network code exists yet.** This is the first feature that uses the internet.

## The chosen videos

- 25 of 36 come from one channel, Renaissance Periodization. The rest: OPEX Fitness (5), PureGym (4), Rob Morgan (1), VIVEHealthandFitness (1). Most are 9 to 17 seconds long; the longest is 44. Titles, links, lengths and views are in `DATA_SOURCES.md`.
- **They were picked from their details and three still frames each, not watched in full.** Play each one once, and check that it shows the right exercise and agrees with our tips. Look hardest at:
  - Treadmill Incline Walk: one frame shows hands near the rails, and our tip says not to hold them.
  - Cable Lateral Raise: the video shows the leaning version.
  - Hanging Leg Raises: the straight-leg version.
- **Equipment variants are fine** (user, 2026-12-25): a standing machine for Machine Lateral Raise and an EZ bar for Cable Biceps Curl are accepted. What matters is correct form. Separate exercises per variant come later (roadmap backlog).
- **Replacing one, or adding one for a new exercise:** same channels first; the exact exercise and equipment; embedding allowed; HD; short; healthy views. Update both `data/exercise-guides.json` and `DATA_SOURCES.md`.
- The clips are short, so consider whether they should loop (a playback decision to brainstorm with the user).

## YouTube's rules (from its developer docs, read 2026-12-25)

- Use the official embedded player in a `WKWebView`. That is an Apple framework: no dependency, API key or account.
- The app must identify itself with an HTTP `Referer`, which is empty by default in a web view. Set it through `loadHTMLString(_:baseURL:)` or a request header. Without it, players fail with "error 153".
- The player must be at least 200×200 points, with nothing drawn on top of it, and must not autoplay before it is visible.
- Never download, cache or store the video, and never play it in the background.
- Sources: [required minimum functionality](https://developers.google.com/youtube/terms/required-minimum-functionality), [developer policies](https://developers.google.com/youtube/terms/developer-policies), [player parameters](https://developers.google.com/youtube/player_parameters).

## Traps

1. **Auto-lock.** The user ruled that the phone must auto-lock during a workout. A playing video may keep the screen on. That's reasonable while the user is watching, but check that auto-lock returns once the video ends, is paused or the sheet closes.
2. **The user's music.** Opening the sheet must not stop it. Starting muted, or waiting for a tap on play, are the likely answers. Test on the phone with music playing.
3. **No signal, or a video that has been removed or can't be embedded.** Show the thumbnail and tips with a plain message and the "Find on YouTube" button. Never an endless spinner or a blank box.
4. **Existing taps.** `FoldedExerciseRow` is already one big button (fold/unfold). `ExerciseRow` merges its contents into one VoiceOver element. The picker's row tap picks the exercise.
5. **Rest timer.** The sheet can open in the middle of a rest. The rest bar and the "Rest over" alert must carry on as normal.
6. **Memory.** A web view is heavy. Create it only when the sheet opens, one at a time, and release it on close.
7. **Links inside the player** can open other pages. Decide what opens in the YouTube app or Safari, and never let the sheet turn into a browser.

## Decisions the user still has to make (brainstorm these; don't assume)

- **Where the tap works:** the name, the thumbnail or a ▶ button? On which of the screens above?
- **Playback:** start by itself (muted), or wait for a tap?
- **"Find on YouTube":** open the YouTube app or Safari? It would leave the workout screen for a moment.

## Constraints and lessons from earlier slices

- **Rules:** everything in `CLAUDE.md`. In particular: Apple frameworks first; $0 (no paid video APIs); xcodegen only, never the `.pbxproj`; explain things in plain terms (the user is new to Swift); a manual test note for UI.
- **Everything else stays offline.** Logging, plan, rest timer and tips must not wait for the network.
- **Privacy:** send YouTube nothing beyond what the player or the search link needs. No workout data.
- **Work location:** this folder, on a branch `slice-5-demos`, not a separate worktree. Git-ignored files the build needs exist only here.
- **Real data:** the iPhone holds the user's real plan and history. UI tests use `-uiTestInMemory` and must not depend on the internet.
- **Deleted models:** any view that takes a model must guard with `isAlive` (`App/Workout/PersistentModel+Alive.swift`). An exercise can be removed or replaced while its sheet is open.
- **No data-model change is expected.** If one turns out to be needed, ask first.
- **Simulators slow this Mac down.** Agree a time with the user before booting one, and shut it down straight after. Compile with a `generic/platform=...` destination when no running app is needed. Don't copy anything on the Mac while the import UI test runs; it probably reads the shared clipboard.
- **iPhone:** install, run and read logs through the Xcode MCP: `XcodeOpenWorkspace`, `XcodeSwitchRunDestination` to the user's iPhone, `RunProject`, `GetConsoleOutput`. Ask the user for phone screenshots.
- **Don't change:** Watch embedding stays off in `project.yml`.
- **Commits:** end with the attribution lines the session's own instructions give.

## Process and skills (use them)

1. `superpowers:brainstorming`: the open decisions above; design doc in `docs/superpowers/specs/`.
2. `superpowers:writing-plans`: plan in `docs/superpowers/plans/`.
3. `superpowers:subagent-driven-development`: a reviewer after every task, then a whole-branch review at the end.
4. Project skills, while writing and reviewing: **swiftui-pro** (sheet, web view), **swift-concurrency-pro**, **swift-testing-pro**. No new skill or tool is needed.
5. Apple docs (`DocumentationSearch`) or Context7 for the web view, and YouTube's docs above for the player. Don't rely on memory.
6. `superpowers:systematic-debugging` for any bug.
7. `superpowers:finishing-a-development-branch`: merge to `main`, and ask before pushing.

## Done means

- Every exercise opens its sheet in one tap. All 36 plan exercises show 2 "do" and 2 "avoid" tips, in airplane mode too.
- With internet, all 36 chosen videos play inside the app on the iPhone 13, and each has been checked against its tips. Without it, the sheet says so plainly.
- "Find on YouTube" works for every exercise, including one that isn't in the guide file.
- On the iPhone: music keeps playing when the sheet opens, auto-lock works again after the video, a running rest is unaffected, and memory doesn't keep growing after 20 opens and closes.
- Unit tests cover the guide lookup, the fallback to form cues, the search link, and that every exercise in `plan.json` has a guide with exactly 2 + 2 tips. Unit and UI tests pass.
- The README explains how to add an exercise's tips and video, and has a manual test note.
- `docs/spec.md` §7 notes slice 5 as built.
- Merged to `main`, with `docs/slices/slice-5-handoff.md` written (see `docs/roadmap.md`). It lists any video that was replaced, and why.

## Out of scope (don't pull in)

- Storing clips in the app, hosting our own clips, or the wger and paid video sources.
- HealthKit (6), progress screens and the Live Activity (7), the Muse connector (8).
- Demos on the Watch.
- Adding new exercises: the user wants that after all 8 slices.
- The backlog in `docs/roadmap.md`, unless the user asks.
