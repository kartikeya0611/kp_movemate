# Slice 5 hand-off: Exercise demos

Written 2026-12-25 for the coordinator session. Merged to `main`: `d7d489d` (demos) and `8d7253b` (one exercise open at a time).
Designs: `docs/superpowers/specs/2026-12-25-slice-5-demos-design.md`, `docs/superpowers/specs/2026-12-25-one-open-exercise-design.md`.
Plan: `docs/superpowers/plans/2026-12-25-slice-5-demos.md`.

## What shipped

- **Demo sheet:** 2 "Do this" and 2 "Avoid this" tips (offline), a YouTube video and "Find on YouTube". The player loads only when
  "Play video" is tapped, starts muted and plays once. An exercise with no guide shows Muse's form cues and no video.
- **Play mark:** a lime play mark on the exercise picture opens the sheet, on the day screen, the workout, the exercise picker,
  Edit Day and History. The user asked for it: tapping the name wasn't easy to discover. A labelled button was rejected as too big.
- **One exercise open at a time** (asked for by the user after testing, outside the brief): the workout shows only the current exercise
  open. Finishing it opens the next. Editing a finished workout still shows every exercise open.
- No data-model change, no new dependency. `Exercise.demoVideoName` is untouched.

## Videos

- None of the 36 chosen videos was replaced. The user played them all on the iPhone and found them fine.
- **Added: Incline Press Machine** (`LiDArz1R2NU`, FIT.nl), with tips. It is on the user's phone but not in `data/seed/plan.json`,
  so the unit test that checks plan exercises doesn't cover it.

## Checked

- 528 unit tests pass on the merged code, and it compiles.
- **iPhone 17e simulator:** all 16 UI tests passed at `e295507`. Two small fixes followed (`7c47233`: the list could shift sideways at large
  text; deleted sets could be counted in set numbers). After them only the two one-open-exercise UI tests were rerun, and passed.
- **iPhone 13 (by the user):** the ticked items in README, "Manual test — slice 5" and "Manual test — one open exercise".
- **Memory on the iPhone 13** (spec §8), Instruments' Activity Monitor during an active workout, 17 videos rather than 20:
  - Each video started its own WebContent process (peak 145-195 MiB) and GPU process (27-48 MiB). All 17 of each ended when the video closed.
  - Workout itself: 48 MiB before the first video, about 54 after the 5th, about 55 after the 17th, never above 57.

## Not checked

- Music while a video plays: worked on an early test build, not rechecked on the final one.
- Auto-lock after pausing a video or closing the sheet; "Find on YouTube" for an exercise with no guide; Play with the video less than half
  in view; opening a Muse file with the sheet open; editing a finished workout with the new layout; VoiceOver.

## Known issues, for the backlog

- The workout list sometimes scrolls back one row when a demo is opened near the top just after an exercise closes. Cause not proven, and
  not rechecked since the scrolling code changed.
- UI tests that open the keyboard on the workout screen log "Invalid frame dimension". Nothing visible; not checked whether it is older than this slice.
- If the Watch finishes an exercise below the open one, the phone's list may scroll back to the open one.
- If a save fails or a file can't be read while a demo is open over the plan editor or a picker, the error may look odd. OK clears it.

## Decisions made while building

- An exercise added mid-workout starts closed if others are unfinished. Cost: one extra tap.
- The keyboard's "Next" stops at the end of the open exercise.
- Links tapped in the player open in YouTube or Safari and never inside the sheet. This also fixed the YouTube logo opening the wrong page.
- The video area scrolls fully into view when Play is tapped, because YouTube requires a visible player of at least 200 × 200 points.
- The demo sheet shows error alerts itself, instead of a new app-wide alert system.
- Play mark and one-open-exercise were built directly rather than by subagents, then reviewed independently together. The final fixes in
  `7c47233` had tests but no separate review.
