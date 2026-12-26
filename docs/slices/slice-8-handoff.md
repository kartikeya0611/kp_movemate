# Slice 8 hand-off: direct Muse connector

Written 2026-12-26 for the coordinator session. **Built, live on Cloudflare, on the iPhone, and used for real by the user the same day.**

Design: `docs/superpowers/specs/2026-12-26-slice-8-muse-connector-design.md`. Plan: `docs/superpowers/plans/2026-12-26-slice-8-muse-connector.md`.
Merged to `main`: see "Slice 8" in `git log`. Setup, everyday use and the manual test: README, "Muse connection".

## What shipped

- **The inbox** (`inbox/worker.js`): one Cloudflare Worker with a D1 database, on the free plan. One plain file, pasted into Cloudflare by hand.
- **The app sends** finished workouts, notes, the plan, body weight and waist. It compares fingerprints with the inbox and sends only what differs, so edits and deletions follow too.
- **Muse reads and sends plans** over MCP with four tools: `get_workouts` (also for one exercise), `get_plan`, `get_body_measurements`, `send_plan`.
- **Plans apply by themselves** when the app is open and nothing is in the way, never during a workout, with one Undo. Removing a day asks.
- **Screens:** one line on the Plan tab, "Plan changes", and the Muse screen, which replaced "Import from Muse". Pasting and files still work, with their preview.
- No data-model change and no new dependency.

## How Muse was connected

1. In the Muse app the user sent the message in README, "Connect Muse": server URL ending in `/mcp`, transport Streamable HTTP, auth type `api_key`, placement `bearer_header`.
2. Muse's key goes into its Secure Vault prompt, never into the chat. When the trial moved from a plain web API to MCP, Muse reused the stored key without asking.
3. Muse speaks MCP version `2025-11-25`, starting with `initialize`. The 2026-07-28 style is supported and tested locally, but no real AI app has used it here.
4. Muse's user agent is `Muse-Workout-Inbox/1.0`. Cloudflare didn't block it.

Before the build, a trial with made-up data showed that both a plain API and MCP work, also from a new chat. The user chose MCP only, so other AI apps can be added later.
Never tried: Muse's scheduled tasks, and Muse in WhatsApp.

## The user's decisions

- MCP only. Muse may read everything: workouts, notes, plan, body weight, waist.
- Muse's plans apply automatically, with Undo. (The brief had preview and confirm.) Removing a whole day still asks.
- The switch pauses; it deletes nothing from the inbox.
- Ticking sets during a workout doesn't send anything; the finished workout is sent.
- Two keys, one for the app and one for Muse. No simplification for other users now.
- Past workouts come in once by pasting Muse's JSON. Muse can't write to the history.

## Checked

- 845 package tests and 58 inbox tests. All 21 UI tests on the iPhone 17e simulator (iOS 27.3).
- In the final review, the app's real sync code ran against the real `worker.js` on the Mac: 600 workouts uploaded, a plan applied, a day removed, undone.
- Security review: nothing of high or medium severity. No key, address or account ID in the code or its history.
- **By the user, on the iPhone 13 with the real inbox and Muse:** connected; Muse described the current plan correctly; Muse's JSON history imported; Muse described the last workout;
  a plan change from Muse applied by itself and showed under "See changes"; Undo restored the plan; the change didn't come back after reopening.
- **In Cloudflare:** no errors after the uploads, and the key shows as `********` in the request opened.

## Not checked

The full list is README, "Manual test — slice 8". The ones that matter most:

- Finishing a real workout in the app and locking the phone at once: does Muse know it without the app being opened again?
- Finishing a workout in airplane mode, then coming back online.
- A plan arriving during a workout; removing a day (Remove and Keep); Undo after a hand edit.
- Scrolling while the app is sending, VoiceOver, the largest text size, and replacing a key.
- A failing save on the iPhone (full disk). The app's answer to it is tested only on the Mac.

## Watch: Cloudflare's computing time

The free plan allows 10 ms per request. On the first real day 99% of requests stayed under **7.3 ms**, though the history is still short. On the Mac the same work takes about 1 ms.
Look again after a few weeks (Worker → Metrics → CPU time). If it climbs, first let `get_workouts` return fewer workouts at once, and look at how many rows one `exercise` question reads in D1.

## Known limits, for the backlog

- Undo goes back one update. Two updates from Muse at different times: the plan before the first is gone.
- Undoing a history import, importing it again and then undoing a Muse update can leave an exercise in the library twice. No sets are lost.
- After Remove the other days keep their numbers (Day 1, Day 3), as with imports.
- The inbox isn't a backup: it follows the phone. After a reinstall, bring the history back before connecting (README).
- Importing history brings no notes, start times, warm-up or drop marks, or body measurements.
- A connect failure isn't shown if the Muse screen is closed while connecting.
- A store that can never be read wouldn't show "Nothing sent since".
- "Delete this workout?" in History doesn't hold a plan back. Applying never deletes workouts.
- Two `send_plan` calls at the same moment can both pass the limits on waiting plans.
- An imported cardio workout with an unknown exercise is shared with an empty weight; waist isn't rounded; a time-zone change can send workouts again.
- An odd tool name (an object instead of text) gives a 500; texts made of thousands of combining accents take about 17 ms to refuse.
- `testRefusedDayNameAsksAgain` (UI test) fails now and then since before this slice.

**A rule for later slices:** every save and delete must stay on the main actor. The export relies on it, and breaking it can crash the app.
**Limits for Muse's plans** are in both `inbox/worker.js` and `MusePlan.swift`; change them together. After a change to `worker.js`, paste and deploy it again.

## Decisions made while building

The build's own rulings, with what each costs if it was wrong. Purely internal steps (which model or task did what, test commands) are left out.

- The app reads its data for Muse on the main thread in small slices, because reading in the background crashed when something was deleted. Cost: small hitches with a long history.
- A plan step is written down before it is taken, and settled at the next launch if the app was cut off. After such a cut, the next plan has its own Undo.
- Undo restores everything or nothing. "Remove" doesn't hide earlier hand edits from Undo's warning.
- A changed start time counts as a change to the workout. A workout deleted while the list is being made is caught by the next sync.
- Uploads are cut at 25 workouts or 900 KB. A single item larger than that is left out, and the sync counts as failed.
- A sync always runs to its end, even if its screen closes. While sharing is off nothing is applied, and an old inbox's waiting plans are dropped after switching.
- Connecting saves the address and key only after a complete first sync. Cost: a slow first upload must finish first.
- Changes saved during a workout are sent when it ends. Leaving the app right after a change sends at once.
- A plan that can't be applied is tried again at the next opening only; newer ones wait behind it.
- Undo, Remove and Keep aren't offered during a workout.
- "Your plan is unchanged" shows only when that is certain.
- The same plan sent twice counts as one, even with its fields in another order.
- Waiting plans are limited to 20 and to 500 KB together, so that one sync stays within Cloudflare's time.
- The inbox tells anyone without a key only that it works, or which part of the setup is missing.
- The app doesn't hide its default request headers (iOS version, language) from the user's own inbox.

## Next: slice 9, the Plan tab (asked for by the user on 2026-12-26)

1. Remove the "+" button. It is "Empty Workout", and the only way to start one.
2. A Muse button that is understandable; the speech bubble isn't. Suggested: the word "Muse".
3. Show on the Plan tab which days are completed and which workout is next.
4. Tapping the week tile opens a calendar; today it shows only this week.

To settle with the user, with mockups: does "completed" mean this week's plan days or all of them, and which day is "next" after one is skipped?
Still waiting: the cloud backup (don't start until they ask).

## Installing

Installed on the iPhone 13 on 2026-12-26 over the earlier version. Signing now lasts until **2 January 2027, about 11:36 am India time**.
Commits after the installed version `da56af7` change only documents and remove the trial folder, so no new install is needed.
