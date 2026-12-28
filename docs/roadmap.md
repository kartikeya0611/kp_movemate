# Roadmap

The coordinator session keeps this file current. A worker session builds one slice and does not edit this file; it leaves a hand-off note instead (see "How a slice runs").

Product spec: `docs/spec.md` (slice list in §7). Project rules: `CLAUDE.md`.

## Slices

| # | Slice | Status | Design / plan | Merge |
|---|-------|--------|---------------|-------|
| 1 | Skeleton + seed data | Done, on iPhone | `docs/superpowers/specs/2026-12-22-slice-1-skeleton-design.md` | 2026-12-22 |
| 2 | Logging (+ polish) | Done, on iPhone | `docs/superpowers/specs/2026-12-22-slice-2-logging-design.md` | `525f9fc` |
| 2b | Plan editor (by hand) | Done, on iPhone (a few checks unticked, see Open follow-ups) | `docs/superpowers/specs/2026-12-25-slice-2b-plan-editor-design.md` | `6380875` |
| 3 | Muse import (paste, file, Open in) | Done, on iPhone | `docs/superpowers/specs/2026-12-23-slice-3-import-design.md` | `647fb76` |
| 4 | Rest timer + Watch | Merged. iPhone part on iPhone; Watch app run in simulators only. **Real-Watch check pending registration** (see Open follow-ups) | `docs/superpowers/specs/2026-12-25-slice-4-rest-watch-design.md` | `118ab3c` |
| 5 | Demos (YouTube video, tips) + one exercise open at a time | Done, on iPhone (a few checks open, see Open follow-ups) | `docs/superpowers/specs/2026-12-25-slice-5-demos-design.md` | `d7d489d`, `8d7253b` |
| 6 | HealthKit write | **Parked** by the user (2026-12-25, see Standing decisions) | n/a | n/a |
| 7 | Lock Screen rest timer (Live Activity), then progress screens and body weight | Done, installed on iPhone. **Most iPhone checks still open** (see Open follow-ups) | `docs/superpowers/specs/2026-12-25-slice-7a-lock-screen-timer-design.md`, `docs/superpowers/specs/2026-12-26-slice-7b-progress-design.md` | `a2fb213`, `d756125` |
| 8 | Direct Muse connector (free-tier cloud inbox) | Done, live on Cloudflare, on iPhone, used with real data. **Part of the manual test still open** (see Open follow-ups) | `docs/superpowers/specs/2026-12-26-slice-8-muse-connector-design.md` | `d1caa36` |
| 9 | Plan tab: completed days and next workout, calendar, clearer Muse button, no "+" | **Built together with slice 13** (the user's order, 2026-12-29). Its brief, `docs/slices/slice-9-brief.md`, will be worked into the slice 13 brief | n/a | n/a |
| 10 | Cloud backup and restore | **In progress** (2026-12-29), branch `slice-10-backup`. Brief: `docs/slices/slice-10-brief.md` | n/a | n/a |
| 11 | Known issues: go through the backlog's defects and missing tests | **Last**, after 14. Brief not written | n/a | n/a |
| 12 | Gym fixes: one "Rest over" instead of two, a countdown for treadmill and other cardio, less tapping on the Watch | **Started next to slice 10** (2026-12-29), in the folder `kp_movemate-slice-12`; merged after it. Brief: `docs/slices/slice-12-brief.md` | n/a | n/a |
| 13 | New look for the whole app, with a muscle map | **After slice 12, together with slice 9.** Brief not written. Notes below, "Slice 13" | n/a | n/a |
| 14 | Many more exercises, and our own animations with the target muscles highlighted (with a skill to make them) | **After slice 13.** Brief not written. Notes below, "Slice 14" | n/a | n/a |

## The plan from here (agreed with the user, 2026-12-29)

Slices may run side by side when each has its own folder and simulator (2026-12-29). They are merged one at a time, in this order, and the iPhone is used by one at a time. After each one the coordinator checks the hand-off and writes the next brief.

1. **Slice 10, backup.** In progress. Afterwards the user's data is safe on iCloud Drive.
2. **Slice 12, gym fixes.** One notice when a rest ends, a countdown for the treadmill, fewer touches on the Watch.
3. **Slices 13 and 9, the new look.** Research on the web, a few clearly different directions for the user to choose from (they like Hevy), then mockups. Then the muscle map, and the Plan tab changes in the new style: no "+", a clear Muse button, completed days and next workout, calendar.
4. **Slice 14, exercises and animations.**
   - A: a trial of 3 animations. The user says whether they like the style; if not, the animations stop here and B goes on.
   - B: a much larger exercise list, each with 2 "do" and 2 "avoid" tips and a YouTube video.
   - C: the skill, then animations for all exercises in batches, each checked by a separate Claude reviewer.
5. **Slice 11, known issues.** Last, because the new look changes many of the same screens.
6. **The user's manual tests** from all slices, in one go. Alerts and Muse will partly be tested by normal gym sessions before that.

Along the way, for the user: renew the app every week, register the Watch on a borrowed Mac when one is available, and look at Cloudflare's computing time in mid to late January 2027.

## Open follow-ups

- **Register the Watch on a borrowed Mac (once). Open; waiting for a Mac to borrow.** Until this is done, the Watch app can't go on the real Watch and spec §8's first check can't pass. Steps and the real-Watch checklist are in `docs/slices/slice-4-handoff.md`. Watch embedding stays off in `project.yml` until then. To settle once it's registered:
  - whether the work Mac, which can't see the Watch, can install the Watch app through the iPhone (untested assumption);
  - phone → Watch updates, which the simulator couldn't test.
  - Skip on the Lock Screen card may reach the Watch late, so it could buzz for a skipped rest; and whether the card should still show on the Watch next to our own app (slice 7 hand-off);
  - whether the rest buzz arrives while Apple's Workout app is running on the Watch. The user starts it at every session.
- **Finish the slice 8 checks on the iPhone** (unticked in the README, "Manual test — slice 8"). Connecting, Muse reading the plan and last workout, the history import, a plan change applying by itself, and Undo passed on 2026-12-26. The ones that matter most:
  - finish a real workout and lock the phone at once: Muse knows it without the app being opened again;
  - finish a workout in airplane mode, then come back online;
  - a plan arriving during a workout;
  - removing a day, with both Remove and Keep.
- **Check Cloudflare's computing time again in mid to late January 2027** (Worker → Metrics → CPU time). On day one 99% of requests stayed under 7.3 ms of the 10 ms allowed; it may rise as the history grows. What to do if it climbs: `docs/slices/slice-8-handoff.md`.
- **Do the slice 7 checks on the iPhone.** The user first used the app in the gym on 2026-12-29 and reported three things (slice 12), not these checks one by one. Full lists in the README, "Manual test — slice 7". The ones that matter most:
  - exactly one "Rest over" with the Watch on, with it off, and with Apple's Workout app running;
  - no "Rest over" after tapping Skip on the locked phone;
  - the card on the Watch: readable, up to date, and not taking the screen from Apple's Workout app;
  - finishing, discarding or force-quitting leaves no old card behind;
  - Progress matches History, also after a workout is edited or deleted; charts scroll and can be tapped; body weight can be added, corrected and deleted.
- **Renew the app's signing before 2 January 2027, about 11:36 am India time,** then weekly. The user says "renew the app" (skill `renewing-the-iphone-app`).
- **Finish the slice 5 checks on the iPhone** (unticked in the README's slice 5 lists). Memory passed on 2026-12-25 (17 videos). Still open: music while a video plays; auto-lock after a pause and after closing the sheet; "Find on YouTube" for an exercise with no guide; Play with the video half off screen; a Muse file opened over the tips; editing a finished workout; VoiceOver.
- **Finish the slice 2b checks on the iPhone** (unticked in the README's slice 2b list): edit a day while its workout is open; import a Muse plan after hand edits; open a Muse file while the editor is open; VoiceOver and the largest text size.

## Standing decisions (the user's; don't re-open without asking)

- $0, local-first, Apple frameworks only, public repo (never commit `data/seed/history.json`, `data/exercise-images/*.jpg`, `Local.xcconfig`, the Team ID).
- The native Watch app is a must-have; Live Activity and notification mirroring are only stopgaps.
- Free Apple account: weekly renewal accepted (a plain reinstall doesn't renew; use the skill). Time-sensitive notifications are impossible; README has the Focus workaround.
- Plan editor (2b): each change saves at once, with no Cancel or undo. Exercises can't be renamed or created in the app. The editor's limits don't apply to Muse files, and imports don't warn about hand edits (2026-12-25).
- Lock Screen card: shown for the whole workout, put back if swiped away, and Skip is its only button. It adds no alert: "Rest over" is the one signal, and every rest's end must be heard or felt (2026-12-25).
- Progress: clean screens and nothing that needs explaining. No estimated strength number is shown or spoken. Dates from another year show their year (2026-12-26).
- **Muse's plans apply by themselves**, never during a workout, with one Undo for the last update. Removing a day asks first. This replaced "always preview" from the slice 8 brief (2026-12-26).
- Muse connects over MCP only, so other AI apps can be added later. It may read workouts, notes, plan, body weight and waist, and can't change the history. Switching sharing off only pauses it; the inbox keeps its data (2026-12-26).
- Plans pasted or opened as a file keep the preview. Days missing from a file are kept unless "Also remove these days" is on (off by default). Undo exists only for the last history import; these plan imports have no undo.
- **No "Copy for Muse" export.** Muse reads progress only through the direct connection in slice 8 (decided 2026-12-24).
- **The phone auto-locks during a workout.** The keep-awake was removed in slice 4; don't bring it back (2026-12-25).
- The user's Watch is the **40 mm** SE 3: check Watch layouts at that size first.
- The device a set is ticked on owns the rest alert; Watch ticks always buzz the wrist (2026-12-25).
- **Apple Health (slice 6) is parked.** The user starts Apple's Workout app on the Watch for the whole session, so saving a second workout would duplicate it (2026-12-25). Confirmed on 2026-12-29: they don't want to stop using it for any session, so our app must not start its own workout session on the Watch.
- **Demo videos stream from YouTube** (ads accepted); nothing is stored in the app. Each exercise has 2 "do" and 2 "avoid" tips that work offline, and a "Find on YouTube" button. We choose the videos (views, length, one channel if possible) without waiting for the user's approval (2026-12-25).
- **Adding an exercise in a new app version:** we research it and add its tips and video. Many more exercises come with slice 14.
- Simulators slow this Mac down: boot them only for a specific check and shut them down straight after. No need to ask first (2026-12-26).

## Backlog (picked up only when the user says so)

**Slice 10: cloud backup of workouts.** Asked for on 2026-12-26 as its own slice. Until it ships the only full copy of their data is inside the app on the iPhone; the Muse inbox follows the phone and isn't a backup.
- Idea: after every finished workout, save a full backup file to a folder the user picks once in iCloud Drive, and keep the last few. "Restore from backup" brings back workouts, plan and body weight on a new phone.
- iCloud sync (CloudKit) needs the paid account. Saving to a picked folder hasn't been tried on the iPhone. Details in `docs/slices/slice-7-handoff.md`, "Suggested next".

**Slice 12: from the user's first gym session (2026-12-29).**
- **Two notices when a rest ends.** The Lock Screen card stays on 0:00 with the next set, and "Rest over" below it names the same set. The user wants one: the timer turning into the next-exercise notice. The app is paused on a locked phone, so it can't change the card at that moment. To try on the iPhone first: ActivityKit can schedule a card with its own alert for a set time (`request(…alertConfiguration:start:)`), while the resting card is ended with a removal time. A scheduled card can only be requested with the app on screen, or from a Live Activity button, so ticks from the Watch need another answer. "Exactly one alert, always heard or felt" still holds.
- **Cardio countdown.** Treadmill and other cardio rows have only a minutes box and a tick; `RestRules` starts no timer for them. The user wants to start a countdown from the row's minutes and be told when it ends, also with the phone locked. To settle: whether the end ticks the row, pausing, and stopping early.
- **The Watch keeps showing Apple's Workout app,** so the timer or next set takes 2 or 3 touches. **Decided by the user (2026-12-29): Apple's Workout app keeps running in every session; our app never replaces it.** So Apple's screen stays in front, and the goal is only fewer touches and a rest end that is felt without looking. To check on the user's Watch: the Live Activity settings for our app (Watch app on the iPhone, Smart Stack), and later, once the Watch is registered, our own Watch app's buzz while Apple's app runs.
- AlarmKit was looked at: its alert breaks through silent mode and shows on the Watch, but has to be stopped by hand. Perhaps right for the treadmill, too much for every rest.

**Slice 13: the look (user, 2026-12-29).** "Fine and easy to use", but no wow; it should look like an app people would pay for.
- **Muscle map:** show which muscles were trained on a day and highlight them on a body, from that day's workouts. Every exercise already has `primaryMuscles` (20 names in the seed plan, without cardio), but no secondary muscles. Muse can add other names, so an unknown one needs a fallback. The body drawing must be our own or freely licensed.
- **Seen by the coordinator:** the exercise pictures come from two sources with different styles, and some have an unconfirmed licence. One accent colour and similar dark cards everywhere.
- **The user likes Hevy's interface** and has no other picture of a good look in mind. The slice starts with research on the web: show them a few clearly different directions to choose from, then mockups.
- Body drawings under the MIT licence exist (for example `react-native-body-highlighter`, `Jsplice/MuscleMap`). Only their shapes would be used, not the packages. Check the licence files first.
- Still holds: clean screens, nothing that needs explaining, mockups approved first, $0, Apple frameworks, light on memory.

**Slice 14: exercise animations (user, 2026-12-29).** Short loops that show how an exercise is done and highlight the muscles it targets, like Hevy's. The user wants a project skill that makes new ones faster, and a check of each one against the exercise's name and description.
- Hevy's animations can't be copied. No free, openly licensed set was found (web search, 2026-12-29): the big free collections hold GIFs that belong to Gym Visual. Bought sets cost money (one seller's gym pack is listed at 249, currency not shown).
- Proposed: draw them in code, a simple figure moving between positions, in the style and with the body from slice 13. Offline, tiny, no video files, so the "no video files, no GIFs" rule holds. YouTube videos stay for the real form.
- Trial first with 3 different ones (for example Lat Pulldown, Dumbbell Incline Bench Press, Machine Hack Squat). If the user doesn't like them, stop.
- Checking: a separate reviewer compares start, middle and end pictures with the tips, form cues and the chosen YouTube video; and anything that fails is redone. **The user chose the Claude reviewer alone (2026-12-29):** they don't approve each animation, only the style in the trial.

- **Many more exercises (user, 2026-12-29).** The app has about 36. Use other apps' lists to see what is missing, but write our own names and texts; free-exercise-db (Unlicense) is an open list to start from. Suggested size: about 150, covering each muscle and each kind of equipment, with the variants the user asked for earlier (standing and seated, EZ bar and straight bar). The user sees the list before the work starts.
  - The starter plan loads only on a new install (`PlanImporter.seedIfEmpty`), so the phone in use needs its own way to get new exercises, without doubles and without changing what Muse or the user edited.
  - Muse receives the whole library with the plan. Four times as many exercises must stay within the limits in `inbox/worker.js` and Cloudflare's 10 ms.
  - The picker needs a filter by muscle or equipment at that size.
  - Secondary muscles would help the muscle map. Keeping them in the guide file avoids a data-model change.
  - Pictures: mixed styles and unclear licences today. The animations could replace them.

**Slice 11 takes the defects and missing tests from the lists below.** Reading Apple Health stays in the backlog until the user picks it. The equipment variants moved to slice 14.

From slice 8 (rarer cases are under "Known limits" in its hand-off):
- Undo goes back one Muse update only.
- Undoing a history import, importing it again and then undoing a Muse update can leave an exercise in the library twice. No sets are lost.
- Importing history brings no notes, start times, warm-up or drop marks, or body measurements.
- A connect failure isn't shown if the Muse screen is closed while connecting.
- Never tried: Muse's scheduled tasks, and Muse in WhatsApp.
- The UI test `testRefusedDayNameAsksAgain` fails now and then; it did before slice 8.

From slice 7:
- If a rest ends with the phone locked, the card stays on 0:00.
- iOS stops updating the card after 8 hours. If Live Activities are then turned off and another workout is started, the old card can stay.
- A tap on the card while a dialog is open: what iOS does is unknown.
- `ActivityCardPresenter`, the part that talks to iOS, has no unit tests.

From dropping slice 6:
- Read the Watch's workout from Apple Health and show its duration, heart rate and calories next to the sets.

From slice 5:
- The workout list sometimes jumps back one row when a demo is opened near the top just after an exercise closes. Cause unknown; not rechecked since the scrolling code changed.
- If the Watch finishes an exercise below the open one, the phone's list may scroll back to the open one.
- UI tests that open the keyboard on the workout screen log "Invalid frame dimension". Nothing visible.
- An error shown while a demo is open over the plan editor or a picker may look odd. OK clears it.

From slice 5 planning:
- Separate exercises for each equipment variant (for example standing and seated lateral raise machine, cable curl with an EZ bar or a straight bar), each with its own tips and video. The user wants this later (2026-12-25).

From slice 3:
- Plan-file value checks (sets ≤ 0, negative rest, rep low > high, empty day name). These need the user's say on limits.
- A UI test for Undo while History is open (that crash was found twice by hand).
- History duplicate detection compares exact noon start times, so it breaks after a time-zone move.
- A lone CR or U+2028 makes the error's line and column disagree (unlikely with Muse).
- The Undo record stays in place if it can't be decoded or encoded.

From slice 4 (rarer edge cases are under "Known limits" in its hand-off):
- If the phone goes out of range while the Watch app is in the background, a rest started on the phone doesn't buzz the wrist.
- On the 40 mm Watch, text larger than the default makes the rest screen scroll, so the Crown no longer changes the rest.

From slice 2b:
- Cardio rows don't show edited sets or rest.
- VoiceOver isn't told when a day name is refused.
- A Muse file opened while the Add Day box is up on the empty Plan screen isn't held back.
- Missing unit tests: the rest rounding in `PlanExerciseEditorView`, and a Watch workout whose plan day was deleted.
- After hand reordering, a Muse file can give two days the same number until the next hand edit to the list of days.
- The import UI test failed once and then passed with no code change; the likely cause is the Mac's shared clipboard (not proven).

## How a slice runs

1. **Coordinator** writes `docs/slices/slice-N-brief.md` and checks any blocker the brief names before handing over.
2. **Worker**: a fresh Claude Code session opened in this folder, started with "Read `docs/slices/slice-N-brief.md` and start." It follows the brief's process: brainstorm with the user, design doc, plan, subagent-driven build, simulator and iPhone checks, merge to `main`, push only after asking.
3. **Worker** finishes by writing `docs/slices/slice-N-handoff.md`: what shipped, the merge commit, the rulings it made, what wasn't verified, and new backlog items. It then commits that file.
4. **Coordinator** reads the hand-off, updates this file, and writes the next brief.

Two workers can run side by side if each has its own folder (git worktree), branch and simulator, and the brief says how they share the iPhone. Merges and iPhone installs happen one at a time, and the later slice takes in `main` and tests again before it merges.
