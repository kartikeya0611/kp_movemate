# Roadmap

The coordinator session keeps this file current. A worker session builds one slice and does not edit this file; it leaves a hand-off note instead (see "How a slice runs").

Product spec: `docs/spec.md` (slice list in §7). Project rules: `CLAUDE.md`.

## Slices

| # | Slice | Status | Design / plan | Merge |
|---|-------|--------|---------------|-------|
| 1 | Skeleton + seed data | Done, on iPhone | `docs/superpowers/specs/2026-12-22-slice-1-skeleton-design.md` | 2026-12-22 |
| 2 | Logging (+ polish) | Done, on iPhone | `docs/superpowers/specs/2026-12-22-slice-2-logging-design.md` | `433308e` |
| 2b | Plan editor (by hand) | Deferred; user picks when | n/a | n/a |
| 3 | Muse import (paste, file, Open in) | Done, on iPhone | `docs/superpowers/specs/2026-12-23-slice-3-import-design.md` | `75a8e55` |
| 4 | Rest timer + Watch | **Next**, simulator only until the Watch is registered (borrowed Mac). Brief: `docs/slices/slice-4-brief.md` | n/a | n/a |
| 5 | Demos (HD loops, cues) | Waiting | n/a | n/a |
| 6 | HealthKit write | Waiting | n/a | n/a |
| 7 | Progress screens, body metrics, Lock Screen rest timer (Live Activity) | Waiting | n/a | n/a |
| 8 | Direct Muse connector (free-tier cloud inbox) | Waiting | n/a | n/a |

## Standing decisions (the user's; don't re-open without asking)

- $0, local-first, Apple frameworks only, public repo (never commit `data/seed/history.json`, `data/exercise-images/*.jpg`, `Local.xcconfig`, the Team ID).
- The native Watch app is a must-have; Live Activity and notification mirroring are only stopgaps.
- Free Apple account: weekly re-install accepted. Time-sensitive notifications are impossible; README has the Focus workaround.
- Plan editor is "2b"; its timing is the user's call. The Live Activity stays in slice 7.
- Plan imports: days missing from a file are kept unless "Also remove these days" is on (off by default). Undo exists only for the last history import; plan imports have no undo.
- **No "Copy for Muse" export.** Muse reads progress only through the direct connection in slice 8 (decided 2026-12-24).

## Backlog (picked up only when the user says so)

From slice 3:
- Plan-file value checks (sets ≤ 0, negative rest, rep low > high, empty day name). These need the user's say on limits.
- A UI test for Undo while History is open (that crash was found twice by hand).
- History duplicate detection compares exact noon start times, so it breaks after a time-zone move.
- A lone CR or U+2028 makes the error's line and column disagree (unlikely with Muse).
- The Undo record stays in place if it can't be decoded or encoded.

## How a slice runs

1. **Coordinator** writes `docs/slices/slice-N-brief.md` and checks any blocker the brief names before handing over.
2. **Worker**: a fresh Claude Code session opened in this folder, started with "Read `docs/slices/slice-N-brief.md` and start." It follows the brief's process: brainstorm with the user, design doc, plan, subagent-driven build, simulator and iPhone checks, merge to `main`, push only after asking.
3. **Worker** finishes by writing `docs/slices/slice-N-handoff.md`: what shipped, the merge commit, the rulings it made, what wasn't verified, and new backlog items. It then commits that file.
4. **Coordinator** reads the hand-off, updates this file, and writes the next brief.

One worker at a time. Each slice must run on the iPhone before the next starts, and there's one phone, one Xcode run destination and one simulator setup.
