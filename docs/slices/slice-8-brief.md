# Slice 8 brief: Direct Muse connector

From the coordinator session, 2026-12-26. You are the worker for this slice. Read this brief, then `CLAUDE.md`, `docs/roadmap.md`, `docs/spec.md` (§0, §2 item 6, §5, §9 item 6), `docs/slices/slice-7-handoff.md` and `docs/superpowers/specs/2026-12-23-slice-3-import-design.md`.

The user wants this finished before they start logging real workouts.

## Goal

Muse (Meta's AI agent, the user's coach) and the app exchange data without copy and paste:

1. **Muse reads** the user's recent workouts and current plan.
2. **Muse sends** a new plan. The app shows the preview it already has, and nothing changes until the user confirms.

Between them sits a small private "inbox" on a free cloud service. Muse can't reach the phone directly, and the phone stays the master copy.

## Decided by the user (don't re-open)

- Muse reads progress only through this connection. No "Copy for Muse" export.
- A plan import always shows a preview and never applies by itself.
- $0, on a free tier that asks for no card.
- Cloud **backup** is separate and parked. Don't build it here, even though the inbox looks similar.

## Step 1: prove the connection before designing anything

What is known comes from third-party guides (read 2026-12-26). Meta's own help pages could not be read, and the guides disagree:

- Most say Muse can use a plain web API if it is given the API's documentation, or an MCP server at a public HTTPS address. One says it needs an MCP server with OAuth sign-in.
- Most say you set it up by asking Muse in chat, and that the key goes into a secure prompt, never the chat. A Settings form may exist on some accounts only.
- A bearer key (`Authorization: Bearer …`) is the commonest example.
- **Nobody confirms that a custom connector can write (POST), or that it works in scheduled tasks.**
- Custom connectors may work only in the Muse app, not in WhatsApp.
- Muse reached India in December 2026. Whether custom connectors are available there is not confirmed.

So build the smallest possible inbox, holding **one made-up workout**, and have the user connect Muse to it. Check in this order, and write down exactly what worked:

1. Muse reads the made-up workout, using a plain API with a bearer key and a short description of it.
2. If that fails, try the same thing as an MCP server.
3. Muse sends a small made-up plan.
4. In a new chat, Muse can still use the connector.
5. The iPhone reaches the inbox on the user's home Wi-Fi and mobile data.

**If reading fails both ways, stop and tell the user.** If only writing fails, go on with reading, and plans keep arriving by paste or file.

## Blockers and inputs

- **The user needs a Cloudflare account** (free; Cloudflare says no card is needed). They create it themselves. Never ask for the password.
- **No tool to install at first.** A single-file Worker can be pasted into Cloudflare's website. If that becomes a chore, ask the user before adding `wrangler`, Cloudflare's command-line tool.
- **This is a company Mac.** If a page is blocked, don't work around it.

## Why Cloudflare rather than Supabase

- Supabase pauses a free project after about a week with little activity, and one report says its addresses are blocked by some Indian internet providers.
- Cloudflare's free tier allows 100,000 requests a day and includes a small database (D1) and a key-value store (KV). Check the current limits before choosing one: [Workers limits](https://developers.cloudflare.com/workers/platform/limits/), [D1 limits](https://developers.cloudflare.com/d1/platform/limits/), [KV limits](https://developers.cloudflare.com/kv/platform/limits/).

## What exists

- **Baseline (on `47c8abd`):** `swift test` in `Packages/WorkoutCore` passes, 646 tests. The slice 7 hand-off reports all 18 UI tests passing.
- **Formats:** `PlanFile` and `HistoryFile` (WorkoutCore, `Import/`) read Muse's JSON. They can only be read, not written, so exporting is new code. Muse already knows both formats: reuse them.
- **Import:** `AppState.openImport(_:)` shows the preview, and holds a file back while a workout or the editor is open. A plan from the inbox should go through the same door.
- **What the history format leaves out:** set times, rest, set type (warm-up, drop) and notes. Decide whether Muse needs them.
- **Progress numbers:** WorkoutCore `Progress/`, if a summary for Muse is wanted.
- No networking or Keychain code exists yet, apart from the YouTube player.

## Traps

1. **Secrets.** The repo is public. No key, inbox address or account ID in code, docs, logs, screenshots or commits. The user types them into the app once; the app keeps the key in the Keychain.
2. **Two keys:** one for the app, one for Muse, so Muse's can be cancelled or replaced alone. Muse's key may read workouts and drop off a plan, nothing else. Every request without a valid key is refused.
3. **What Muse sends is untrusted.** It goes through the same checks and preview as a pasted file. Limit its size.
4. **Edits and deletions.** A workout corrected or deleted in History must also change or disappear in the inbox. Sending a complete fresh copy of what is shared is simpler and safer than sending changes one by one.
5. **No signal.** Finishing a workout never waits for the network. Unsent data goes out later, without a warning in the user's face.
6. **iOS pauses the app** soon after it leaves the screen, so an upload at "Finish" can be cut off. Try again at the next launch.
7. **A plan seen twice.** Once imported or declined, the same plan must not be offered again. If Muse sends two, the newest wins.
8. **Test runs.** UI tests (`-uiTestInMemory`) and previews never contact the inbox.
9. **One-sided sets and bodyweight** must arrive in a form Muse reads correctly.

## Decisions the user still has to make (brainstorm these; don't assume)

- **What Muse may see:** workouts and plan for sure. Body weight and waist? Workout notes? How far back? Say plainly that this data will be stored at Cloudflare and read by Meta's AI, and that Muse may remember it after the connector is removed.
- **When a plan arrives:** what does the app show, and where?
- **On and off:** where the switch lives, and whether turning it off also deletes everything in the inbox (recommended: yes).
- **Does the user want to see** when data was last sent, or only when something is wrong?

## Constraints and lessons from earlier slices

- **Rules:** everything in `CLAUDE.md`. Apple frameworks only in the app (URLSession, Keychain); the inbox should need no third-party packages.
- **Everything still works in airplane mode**, and with the connector switched off.
- **Privacy:** no name, email or other personal details in what is sent. Use made-up numbers in tests, docs and step 1.
- **UI:** clean screens, nothing that needs explaining, and a mockup approved before building.
- **Work location:** this folder, branch `slice-8-muse-connector`, not a separate worktree. The inbox code goes in its own folder in this repo.
- **Commits** use the GitHub no-reply address already set for this repo.
- **Simulators:** agree a time with the user first, and shut them down straight after.
- **iPhone:** install with the skill `renewing-the-iphone-app` or the Xcode MCP. The USB link drops; retry. Never delete the app.
- **No data-model change is expected.** If one is needed, ask first.
- **Don't change:** Watch embedding stays off in `project.yml`.

## Process and skills (use them)

1. Step 1 above, with throwaway code.
2. `superpowers:brainstorming`: the open decisions; design doc in `docs/superpowers/specs/`.
3. `superpowers:writing-plans`: plan in `docs/superpowers/plans/`.
4. `superpowers:subagent-driven-development`: a reviewer after every task, then a whole-branch review.
5. `/security-review` before merging: this is the first part of the app that faces the internet.
6. Project skills: **swift-concurrency-pro**, **swiftui-pro**, **swiftdata-pro**, **swift-testing-pro**.
7. Context7 for Cloudflare Workers; Apple docs for URLSession and Keychain. Don't rely on memory.
8. `superpowers:finishing-a-development-branch`: merge to `main`, and ask before pushing.

## Done means

- After a workout is finished on the iPhone, Muse can describe it set by set, correctly.
- After it is edited or deleted in History, Muse's next read matches.
- Muse sends a plan; the app offers the preview; confirming applies it, declining changes nothing, and it isn't offered again. (If step 1 showed Muse can't write, the hand-off says so.)
- A workout finished in airplane mode reaches Muse after the phone is back online and the app is opened.
- Requests with no key or a wrong key are refused. Muse's key can't do anything beyond its job.
- Switching the connector off stops all sending, and does what the user chose with the stored data.
- Unit tests cover the export, what is shared, retries and repeated plans. The inbox has tests for its key checks. Unit and UI tests pass.
- The README explains the setup in exact steps (Cloudflare, app, Muse), how to replace a key, and has a manual test note. It contains no real address or key.
- `CLAUDE.md` and `docs/spec.md` (§0, §2, §7) describe the connector as built, including that shared data leaves the phone.
- `docs/slices/slice-8-handoff.md` is written, and says exactly how Muse was connected.

## Out of scope (don't pull in)

- Cloud backup and restore (parked until the user asks).
- Muse changing or deleting workouts, or applying a plan by itself.
- Apple Health (slice 6, parked), any chat with Muse inside the app, and more than one user.
- The backlog in `docs/roadmap.md`, unless the user asks.
