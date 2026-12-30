# Workout (kp_movemate)

Personal iPhone + Apple Watch workout logger. SwiftUI + SwiftData, local-first, $0 to run.
Spec: `docs/spec.md`.

## Setup

1. Install the tools: Xcode 27, then `brew install xcodegen xcbeautify`.
2. Download the exercise photos (personal use, git-ignored): `scripts/fetch-exercise-images.sh`
   (the exercise sheet shows one beside the name; without them the app still builds and shows equipment icons there).
   Likewise `data/seed/history.json` (Muse's past sessions, git-ignored) is bundled when it is present on the building Mac
   and loaded once on first launch; the app builds and runs fine without it.
3. Generate the Xcode project: `xcodegen` (run again after every change to `project.yml`).
4. Signing (once): add your Apple ID in Xcode → Settings → Accounts. Open `Workout.xcodeproj`,
   select the **Workout** target → Signing & Capabilities → Team → your Personal Team.
   Copy the 10-character ID that Xcode writes (`grep DEVELOPMENT_TEAM Workout.xcodeproj/project.pbxproj`)
   into `Local.xcconfig` (`cp Local.xcconfig.example Local.xcconfig` first), then run `xcodegen` again so it sticks.
   `Local.xcconfig` is git-ignored; never commit the Team ID.
5. Connect the iPhone, choose the **Workout** scheme and the iPhone, and press Run.
6. First install only: on the iPhone, Settings → General → VPN & Device Management → your Apple ID → Trust
   (and turn on Developer Mode if asked). Free signing expires after 7 days. To renew it at any time, tell Claude Code "renew the app"
   (or run `python3 .claude/skills/renewing-the-iphone-app/scripts/renew.py renew`). Never delete the app: that deletes your workouts.

## Backup

The app saves a full copy of your data to a folder you choose in iCloud Drive. **Until you have chosen the folder there is no backup:**
your workouts exist only inside the app on the phone.

### Set it up (once)

1. Open **Workout**, go to **History** and tap **Backup** at the top right.
2. Tap **Choose folder**. Apple's folder screen opens.
3. Go to **iCloud Drive**, make a folder such as "Workout Backups" (hold a finger on an empty spot → **New Folder**), and tap it so that it opens.
4. Tap **Open**. The Backup screen shows **Last backup** with today's time. **In iCloud** turns from "Waiting" to "Yes" once iOS has uploaded the file.

Only a folder in iCloud Drive is accepted, because one under "On My iPhone" would be lost with the phone.

### What it does

- **When:** after every finished workout, and when you leave the app after changing something else (the plan, a note, a body weight). **Back up now** makes one at once.
- **What is saved:** finished workouts with their sets and notes, the plan, the exercise library, body weight and waist. An unfinished workout is left out, and so are Muse's address and key.
- **Who can read it:** the files are plain text without a password. Anyone who can open your iCloud Drive can read them.
- **How many:** the newest 30. An older file is removed only once 30 newer ones are in iCloud, and the one with the most workouts always stays. After a reinstall the app leaves the files from before alone; you can delete those in the Files app.
- **Low Power Mode, or no internet:** the backup is saved on the phone and **In iCloud** says "Waiting". iOS uploads it later by itself.
- **If something is wrong:** the Backup screen says why and what to do. When backups have been failing or waiting for 3 days, one line on the Plan tab says so. There are no notifications.
- **If you turn off Workout in the iPhone's Settings → Privacy & Security → Files & Folders,** the app disappears from that list. To give access back, choose the folder again on the Backup screen.

### Moving to a new phone

This is also the way back after reinstalling the app.

1. On the old phone, if you still have it: History → Backup → **Back up now**, and wait until **In iCloud** says "Yes".
2. Install the app on the new phone (see "Setup") and open it. It says "Welcome".
3. Tap **Restore from backup** and choose the same folder in iCloud Drive. On a new phone iCloud can take a few minutes to show the files.
4. Check the date and the number of workouts, then tap **Restore**. "Older backups" lists the others.
5. **Only then connect Muse** (see "Connect the app"). Connecting first would make the inbox match an empty phone.

New backups go to the same folder. If you tapped **Start new** by mistake, History → Backup still offers **Restore from backup** until you change something.
The app never offers to restore over your own data.

### Manual test — slice 10

Never delete the app from your phone to try a restore. Restoring is tested on the simulator (`RestoreUITests`).

- [x] Installing over the existing app keeps the plan and history, and there is no "Welcome".
- [x] Choose the folder: **Last backup** shows today and **In iCloud** turns to "Yes".
- [ ] **Back up now** says "Up to date" when nothing has changed.
- [ ] The Backup screen does not offer "Restore from backup".
- [ ] Finish a real workout and lock the phone at once: the folder has a new file.
- [ ] Finish a workout in airplane mode: it finishes as usual, and the backup goes up once you are online.
- [ ] Choose a folder under "On My iPhone": it is refused, and the old folder stays.
- [ ] VoiceOver reads each row of the Backup screen as one.
- [ ] On a new or reinstalled phone, one day: restore, check the counts, then connect Muse.

## Muse connection

Muse, your coach, can read your training and send you plans without copy and paste. Between the iPhone and Muse sits your **inbox**:
a small program (a "Worker") with a database, in your own free Cloudflare account. The iPhone keeps the master copy, and the inbox holds a copy for Muse.
Everything else in the app works without it.

### What leaves the phone

- **Sent:** every finished workout (date, start time, length, ticked sets, rest taken, notes), your plan with all its exercises, and every body weight and waist entry.
- **Not sent:** your name, your email, unfinished workouts and sets you didn't tick. A name you type into a note is sent with the note.
- **Where it is stored:** in the database in your Cloudflare account. It also keeps the last 20 plans Muse sent.
- **Who can read it:** Muse, anyone who has one of the keys below or can sign in to your Cloudflare account, and Cloudflare itself.
  Muse gets everything except the start times. Cloudflare's own log of requests can include your internet (IP) address for a few days; its documentation says keys are hidden there.
- **Muse may remember what it has read**, even after you disconnect it or delete the inbox.
- **It isn't a backup.** The inbox is made to match the phone. If the phone's workouts are gone, the next sync removes them from the inbox too.

### Set up the inbox

Do this once, on the Mac. Cloudflare changes its website now and then, so a button may have a slightly different name.
Wherever you read `https://YOUR-ADDRESS`, use your own address. Never write the real one in this repo, which is public.

**Account and Worker**

1. Open `https://dash.cloudflare.com/sign-up`, enter an email address and a password, and select **Create Account**. The free plan is enough and needs no card.
2. Open the email from Cloudflare and confirm your address.
3. In the Cloudflare dashboard, open **Workers & Pages**.
4. Select **Create application**.
5. Choose **Start with Hello World!** (if it then shows **Get started**, select that).
6. Type a name, for example `workout-inbox`. It becomes part of the address.
7. Select **Deploy**.
8. Open the Worker's **Settings** and find **Domains & Routes**. The address there that ends in `workers.dev`, with `https://` in front, is your `https://YOUR-ADDRESS`.

**Database**

1. Open the **D1 SQL database** page from the dashboard's menu.
2. Select **Create Database**.
3. Name it `workout-inbox`, and select **Create**.
4. Go back to **Workers & Pages** and open your Worker.
5. Open the **Bindings** tab.
6. Select **Add binding**, then **D1 database**, then **Add binding** again.
7. As **Variable name**, type `DB`, in capitals.
8. Choose the database `workout-inbox` from the list.
9. Select **Add binding** to save. You don't create any tables: the Worker does that.

**Two keys**

A key is a long password. The iPhone and Muse each get their own, so you can replace one without the other.
Never put a key in a chat, a note, an email or this repo. Keep both in a password manager that you also have on the iPhone.

1. On the Mac, open **Terminal**.
2. Paste this line and press Return. It makes a new key and copies it; nothing is shown.

   ```
   openssl rand -hex 32 | tr -d '\n' | pbcopy
   ```

3. Save it in your password manager as "Workout inbox, APP key".
4. In Cloudflare, open your Worker's **Settings**.
5. Under **Variables and Secrets**, select **Add**.
6. As type, choose **Secret**. With any other type the key stays readable there.
7. As **Variable name**, type `APP_KEY`.
8. Paste the key as **Value**.
9. Select **Deploy**.
10. Do steps 2 to 9 again for a **second, different** key: save it as "Workout inbox, MUSE key", and name it `MUSE_KEY` in Cloudflare.

**Code**

1. In Terminal, go to this project's folder and run `pbcopy < inbox/worker.js`. That copies the whole file.
2. In Cloudflare, open your Worker and select **Edit code** (it may be only an icon, **</>**).
3. Click in the code, press Cmd-A, then Cmd-V. The old code is gone and the new code starts with "The inbox between the iPhone and Muse".
4. Select **Deploy**. If there is only **Save**, select that, open the Worker's **Deployments** tab and deploy the newest version from there.
5. Open `https://YOUR-ADDRESS` in Safari. You should read "The inbox is working, but this request has no valid key."
   If you read "Setup not finished", the rest of that sentence says what is missing.

When `inbox/worker.js` changes later, do these five steps again. The data and the keys stay.

### Connect the app

> **After reinstalling the app, or on a new phone: restore your backup before you connect.** See "Moving to a new phone".
> Connecting makes the inbox match the phone, even an almost empty one, so the old workouts, plan and body measurements in the inbox are deleted or replaced.
>
> Without a backup, only part of it can come back:
>
> - The way back is a history file, see "Importing from Muse by hand". Before connecting, ask Muse for all your workouts as JSON in the app's history format.
>   Muse can read at most 50 at a time, so it may take several files. We haven't tried this yet: check the number of workouts in the preview.
> - It brings back each workout's date, title, length and sets. Notes, start times and the marks for warm-up and drop sets are lost.
> - Body weight and waist can't be imported. Ask Muse for the list and keep it; you would have to type it in again.
> - Import your plan by hand first, then the history. That way the workouts are linked to their plan days, and the exercises keep their details.

1. On the iPhone, open **Workout** and go to the **Plan** tab.
2. Tap the **Muse** button at the top right. The **Muse** screen opens.
3. In **Address**, type `https://YOUR-ADDRESS`. (With `/mcp` at the end it works too.)
4. In **Key**, paste the **APP** key from your password manager, not Muse's.
5. Tap **Connect**. The first time, "Connecting…" stays until everything has been sent.
6. When it has worked, the screen shows **Share with Muse** switched on, and **Last sent** with the time.

The key is kept in the iPhone's Keychain, its safe for passwords. The app never shows it again; you can only replace it.

### Connect Muse

1. Connect the app first, so that there is something to read.
2. Copy this message, put your own address in it, and send it to Muse in the Muse app:

   ```
   Please connect to my workout inbox as a custom connector.
   Server URL: https://YOUR-ADDRESS/mcp
   Transport: Streamable HTTP
   Auth type: api_key, placement: bearer_header
   Ask me for the key in your Secure Vault prompt, never in this chat.
   If you already have this connector, load its list of tools again.

   It has four tools:
   - get_workouts: my finished workouts, set by set
   - get_plan: my current plan, all my exercises, and what happened to the plans you sent
   - get_body_measurements: my body weight and waist
   - send_plan: sends a plan to my app

   Our earlier test is over. Forget its made-up workout and test plan, and the old tool get_recent_workouts.
   From now on the data is real.

   Always read get_plan before you use send_plan. The app applies your plan by itself and I can undo it.
   A day you send replaces that whole day, so send all of its exercises. Leave out days that don't change.
   To suggest removing a day, name it in removeDays; the app then asks me.

   My app's history may still be empty, so get_workouts may return nothing yet.
   Keep all the workout history you have noted for me. We'll load it into the app next.

   To check that it works, tell me my current plan day by day, and when my phone last sent its data.
   ```

3. When Muse opens its Secure Vault prompt, paste the **MUSE** key there. If Muse already has a key for this inbox, it may not ask.
4. Compare Muse's answer with the **Plan** tab in the app.
5. If Muse has past workouts that the app doesn't, bring them in now: see the next part.

This worked on 26 December 2026 with the real inbox. In the trial before that, Muse could still use the connection in a new chat.
Not tested: Muse in WhatsApp, and Muse's scheduled tasks.

### Bring your workout history from Muse

For workouts you told Muse about before you logged them in the app. The connection can't do this by itself; you copy and paste once.

1. Copy this message and send it to Muse:

   ```
   Please give me all the workouts you have noted for me as one JSON code block that I can copy.
   Use only what I really logged. Don't guess or fill in missing sets, weights or dates.
   List anything unclear after the JSON, not in it.
   Leave out workouts that get_workouts already returns.

   Use exactly this format:
   {"version": 1, "workouts": [
     {"date": "2026-12-18", "title": "Pull", "planDay": "Pull", "durationMin": 60, "source": "muse", "sets": [
       {"exercise": "Lat Pulldown", "setIndex": 0, "weightKg": 40, "reps": 10},
       {"exercise": "Lat Pulldown", "setIndex": 1, "weightKg": 40, "reps": 8},
       {"exercise": "Treadmill Incline Walk", "setIndex": 0, "durationMin": 15, "speedKmh": 5.5, "inclineLevel": 10}
     ]}
   ]}

   - date is year-month-day. setIndex starts at 0 for each exercise.
   - Weights are in kg, reps are whole numbers.
   - Use null for weightKg if there was no weight, for durationMin of a workout if you don't know it, and for planDay if no day fits.
   - For one-sided exercises, give each side its own set, with "side": "left" or "side": "right".
   - For cardio, use durationMin, speedKmh and inclineLevel as in the example, without weight and reps.
   - Use exactly the exercise and day names from get_plan where they match.
   - If it is too long for one message, send several complete JSON blocks in this format, each with whole workouts.
   ```

2. Copy only the JSON from Muse's answer, from the first `{` to the last `}`.
3. In the app, tap the **Muse** button on the **Plan** tab, then **Paste**.
4. In the preview, check the number of workouts, the dates and a few weights. Nothing is saved yet.
5. Tap **Import**. If Muse sent several blocks, do steps 2 to 5 for each.
6. Look at **History** and **Progress**. If something is wrong, tap the **Muse** button, then **Undo**: it removes what the last import added.

The app then sends these workouts to the inbox by itself. Workout notes can't be imported this way.

### Everyday use

**Sending**

- A workout is sent a few seconds after you finish it, or when you leave the app right after. Single sets are not sent during the workout.
- A workout you correct or delete in History, a plan edit and a new body weight also go out after a few seconds. During a workout they wait until it ends.
- Without internet nothing is lost and no message appears. The app tries again about every minute while it is open, and each time you open it.

**Plans from Muse**

- A plan arrives when you open the app with internet, and is applied by itself. The app doesn't look for plans while it is closed.
- It is never applied during a workout. The Plan tab then says "Muse's new plan is ready after this workout".
- It also waits while a day or another screen is open. Close it, and the plan is applied.
- Afterwards one line on the Plan tab says what happened, such as "Muse updated Pull". Tap **See changes** for the list.
- The line goes away once you have opened it or started a workout. The list stays on the Muse screen, under **Last change from Muse**.

**Undo**

1. Tap the **Muse** button, then **Undo** under **Last change from Muse**. (**Undo these changes** in the list does the same.)
2. Tap **Undo Changes**.

- Undo puts the whole plan and the exercise list back as they were before Muse's last update. Changes you made by hand since then go too; the app warns you first.
- Your logged workouts stay.
- Only the last update can be undone. Several plans that arrive together count as one. Importing a plan by hand ends the chance to undo Muse's.
- During a workout, Undo has to wait.

**Removing a day**

- Muse can't remove a day by itself. The Plan tab says "Muse suggests removing Upper". Tap **Review**, then **Remove** or **Keep**. Logged workouts keep their sets either way.
- After **Remove**, the other days keep their numbers, so you may see Day 1, Day 3. To number them again, tap the pencil on the Plan tab and move a day.

**Pausing**

- Switch off **Share with Muse** on the Muse screen. The app then sends nothing and takes no plans.
- This deletes nothing: Muse can still read what is already in the inbox. Switch it on again to catch up.

Pasting and choosing files still work, see "Importing from Muse by hand".

### Replace a key

Do this if a key may have been seen by someone else.

**The app's key**

1. Make a new key and save it in your password manager (steps 1 to 3 of "Two keys").
2. In Cloudflare, open your Worker's **Settings**. Under **Variables and Secrets**, choose to edit `APP_KEY`.
3. Paste the new key as its value. If you can't change the value, remove `APP_KEY` and add it again as a **Secret** with the same name.
4. Select **Deploy**. The old key stops working.
5. On the iPhone, tap the **Muse** button, then **Address and key**.
6. Paste the new key and tap **Connect**. This also switches sharing on.

**Muse's key**

1. Do steps 1 to 4 above with `MUSE_KEY`.
2. Tell Muse: "The key of my workout inbox has changed. Ask me for the new one in your Secure Vault prompt." Paste it only there.
   We haven't tried this yet. If Muse keeps using the old key, ask it to remove the connector, then send the message from "Connect Muse" again.

### Delete the data

The app has no button for this.

1. On the iPhone, switch off **Share with Muse**. Otherwise the app sends everything again.
2. In Cloudflare, open the **D1 SQL database** page and select `workout-inbox`.
3. Open the **Console** tab.
4. Paste this line and select **Execute**:

   ```
   DELETE FROM workouts; DELETE FROM documents; DELETE FROM plans; DELETE FROM state;
   ```

5. To check, execute `SELECT count(*) FROM workouts;`. It should answer 0.

Nothing on the phone changes. Switching **Share with Muse** on again sends everything again.
For 7 days, Cloudflare can still restore the database to how it was before. That needs access to your Cloudflare account.
What Muse remembers isn't deleted by this. Ask Muse to forget it.

**To stop for good:** do the steps above, ask Muse to remove the connector, then delete the Worker and the database in Cloudflare.
We haven't checked where Cloudflare has those two buttons; look in the settings of each.

### What the messages mean

While connecting:

| Message | What to do |
|---|---|
| The address must start with https://. | Correct the start of the address. |
| That isn't a web address. Copy the inbox's address again. | Use only `https://YOUR-ADDRESS`, with nothing after it except `/mcp`. |
| That key is too short. It has at least 32 characters. | Copy the whole key again. |
| The inbox refused the key. Copy your app key again. | Use the APP key, not Muse's. If it is the right one, replace it (see above). |
| The inbox didn't answer as expected. Check the address and your connection, then try again. | Open the address in Safari. If you read "Setup not finished", finish that part in Cloudflare. If the page doesn't open, check the address and your internet. |
| The inbox answered, but your iPhone couldn't save the address and key. Try again. | Tap **Connect** again. If it stays, restart the iPhone. |

On the Muse screen:

| Message | What to do |
|---|---|
| The inbox refused the key. Replace it under Address and key. | `APP_KEY` in Cloudflare isn't the key in the app. Paste the right one under **Address and key**. |
| Nothing sent since Monday. The app keeps trying while it is open. | It shows when something has been waiting to be sent for more than a day. Check your internet, then open the address in Safari as above. If the free daily limit is used up, it works again the next day. |
| Last sent: Not yet | Nothing has been sent yet. Keep the app open for a minute. |
| Muse's plan couldn't be used | The reason is below it. Tell Muse the reason and ask for the plan again. |
| Your plan is unchanged. Ask Muse to send it again. | As it says. Without the first sentence, another plan that came with it was applied. |
| You can undo this after the workout. (or "answer") | Finish the workout first. |
| Couldn't undo the changes. / Couldn't save your answer. | Your plan is as it was. Check that the iPhone has free space, then try again. |

On the Plan tab:

| Message | What to do |
|---|---|
| Muse updated Pull / 3 days / your exercises | Tap **See changes**. |
| Muse suggests removing Upper | Tap **Review** and choose. |
| Muse's new plan is ready after this workout | Nothing. It is applied after the workout. |
| Muse's plan couldn't be used | Tap **See why**. |

### Manual test — slice 8

Do these on the iPhone 13, connected to the real inbox and to Muse. Tick what matches.

Setup and keys:

1. [ ] Install over the existing app: the plan and history are still there.
2. [ ] Open `https://YOUR-ADDRESS` and `https://YOUR-ADDRESS/mcp` in Safari. Both say "The inbox is working, but this request has no valid key."
3. [x] Connect with the APP key pasted from the password manager: "Connecting…" shows while the first upload runs, then **Last sent** shows today. Note how long it took.
4. [ ] Watch whether the iPhone offers to save the key as a password: it shouldn't.
5. [ ] Under **Address and key**, paste Muse's key and tap **Connect**: "The inbox refused the key", and the earlier connection still works afterwards.
6. [ ] Switch on airplane mode and try to connect there: "The inbox didn't answer as expected", with no alert.
7. [ ] Under **Address and key**, tap **Connect** with the right key and go back while it is connecting: the Muse screen stays open.
8. [ ] Replace the app's key as described above: open the app before it has the new key, and the Muse screen says the inbox refused the key. Afterwards sending works.

Workouts:

9. [ ] Finish a workout with a one-sided exercise, one without weight, a warm-up or drop set, the treadmill and a note. Muse describes it set by set, correctly.
10. [ ] Finish a workout and lock the phone at once. Without opening the app again, ask Muse: it knows the workout.
11. [ ] Tick a few sets without finishing: Muse doesn't mention them.
12. [ ] Correct a set of that finished workout in History: Muse's next answer has the new number.
13. [ ] Delete a workout in History: Muse no longer finds it.
14. [ ] Finish a workout in airplane mode: nothing warns you or waits. Switch airplane mode off and open the app: Muse knows the workout.
15. [ ] Add a body weight: Muse gives the same number.
16. [ ] Ask Muse for your progress on one exercise: it matches the Progress tab.
17. [ ] Ask Muse to delete or change a workout: it can't.

Plans:

18. [x] Ask Muse to change one day, then open the app: the day changes by itself, the line shows, and **See changes** lists exactly that.
19. [ ] Close and reopen the app: the plan isn't applied a second time.
20. [x] Undo it: the plan is as before and History is untouched. Reopen the app: the plan doesn't come back.
21. [ ] Let Muse change a day, edit the plan by hand, then tap **Undo**: the app warns that your changes go too.
22. [ ] Start a workout, let Muse send a plan, leave the app and open it again: the plan is unchanged and the Plan tab says it is ready after the workout. Finish and return to the Plan tab: it is applied.
23. [ ] Open a day's screen, let Muse send a plan, leave the app and open it again: nothing changes until you go back.
24. [ ] Let Muse suggest removing a day and tap **Keep**: the day stays, and the question doesn't return.
25. [ ] Do it again and tap **Remove**: the day goes, its workouts stay in History, and the other days keep their numbers. **Undo** brings it back.
26. [ ] During a workout, open the Muse screen: Undo isn't offered, and it says you can do it after the workout.
27. [ ] Ask Muse what happened to the plans it sent: it knows which were applied and which were undone.
28. [ ] Paste a plan: the preview shows first. **Cancel** changes nothing. Paste it again and tap **Import**: it is applied, and Undo for Muse's last update is gone.

Switching off, and how it feels:

29. [ ] Switch off **Share with Muse**, finish a workout and let Muse send a plan. Reopen the app: Muse doesn't know the workout but can still read older ones, and the plan isn't applied.
30. [ ] Switch it on again: Muse then knows the workout, and the plan is applied.
31. [ ] Scroll in History and Progress just after opening the app, while it is sending: no stutter.
32. [ ] In airplane mode, everything except the demo videos works as before.
33. [ ] VoiceOver reads the line on the Plan tab, the Muse screen, both fields with their errors, and "Plan changes".
34. [ ] With the largest text size, all of these can be read and used.

In Cloudflare and on the Mac:

35. [ ] In the Worker's **Observability** page, the log lines show no key, workout, plan or measurement. If Cloudflare lists the request's headers, the key in `Authorization` is hidden.
36. [x] There are no errors about too much computing time (CPU), also after the first upload.
37. [ ] After check 16, open the database in Cloudflare, then **Metrics**, and note the rows read. It should be far below the free limit of 5 million a day.
38. [ ] The app's tests, the UI tests and the inbox tests pass (see "Tests"). They cover what is shared, retries, repeated plans, and that each key opens only its own door.
39. [ ] This README, `CLAUDE.md` and `docs/spec.md` describe the connection as it works, without a real address or key. `docs/slices/slice-8-handoff.md` says how Muse was connected.

## Importing from Muse by hand

You don't need this for everyday plans once Muse is connected. It works without the connection and without internet, and it is the only way to import past workouts.
Ask Muse for your plan or workout history as JSON. Then either:

- copy the reply, and in the app tap the **Muse** button on the Plan tab, then **Paste**; or
- save the `.json` file and tap **Choose File** there, or share it to **Workout** from Files.

Here you always see what will change first. Nothing is saved until you tap **Import**. (Only plans that Muse sends through the connection are applied by themselves.)

- **Plan file:** each day in the file replaces that day. Days not in the file are kept, unless you turn on
  "Also remove these days" (past workouts stay in History). A plan imported this way can't be undone.
- **History file:** adds past workouts and skips ones already imported. **Undo** on the Muse screen removes
  what the last history import added.
- If a workout is open, the file waits until you finish or close it. It also waits until you close the finish screen.
- Errors name the line and field, for example `Line 6, …targetSets: expected a whole number`.

## Tests

`cd Packages/WorkoutCore && swift test`

The inbox (needs Node on the Mac, nothing else to install), from the project's folder: `node --test "inbox/*.test.js"`.
Type the quotes too. These tests use a made-up inbox on the Mac and never contact the real one.

UI tests run with the **Workout** scheme (Product → Test in Xcode, or `test_sim` in XcodeBuildMCP). They launch the app with
`-uiTestInMemory`, which uses a throwaway in-memory store, so they never touch your real data.

## Manual test — slice 2

Do these on the iPhone 13 (tick each box):

- [ ] Log a full Pull session in airplane mode: every tick and edit is saved.
- [ ] Single-arm exercises show L and R rows; the rest countdown starts after R.
- [ ] Lock the phone during rest: you hear or feel it when the rest ends.
- [ ] Kill the app mid-workout, reopen it: the Resume bar appears and your ticks are still there.
- [ ] Swap an exercise and remove another during a workout: the plan day itself is unchanged afterwards.
- [ ] In History, edit a finished workout (weight, date) and delete one.
- [ ] The week row on the Plan screen shows a tick for the day you trained.
- [ ] Muse's history shows in History and prefills the PREVIOUS column and the starting weights.
- [ ] Set the text size to large (Settings → Accessibility → Display & Text Size → Larger Text): plan cards still read well.
- [ ] Installing over the existing slice 1 install keeps your plan (it upgrades without losing it).
- [ ] Remove an exercise with ticked sets (⋯ → Remove Exercise → Remove): it disappears, no crash.
- [ ] Swipe-delete a "1 L" row while typing in its "1 R" kg box: both rows go, no crash.
- [ ] Leave a workout unfinished, next day tap Start → "Finish … and start …": yesterday's workout is in History ending at its last ticked set, and today's starts.
- [ ] With the workout screen closed (on the Plan tab), let a rest run out: a sound comes.

### Polish (after slice 2)

- [ ] During a workout the phone auto-locks as usual, even with the workout screen open (this saves battery).
- [ ] ⋯ → Add Note on an exercise: the note shows under its name for today only; the plan day is unchanged.
- [ ] Mark set 2 of a 3-set exercise as a drop set: labels read "1, D, 2", and after ticking set 1 the rest bar says "next: Drop set · …".
- [ ] Finish one exercise (it closes and the next opens), then use Move Up/Down on another: it always moves past the next unfinished exercise.

**Focus modes:** a Focus (Do Not Disturb, Sleep, Work…) silences the end of a rest or walk. The card still changes, but without a sound.

## Manual test — slice 2b

Do these on the iPhone 13 (tick each box). Edit Plan is the pencil button on the Plan tab; Edit Day is the pencil button on a day.

- [x] In airplane mode, change an exercise's sets and rest, close the app and reopen it: both changes are still there.
- [x] Reorder the days and the exercises in a day (press and hold a row, then drag): the new order shows on the plan screens, and the "Day N" numbers follow.
- [x] Add a day, add exercises to it and start a workout from it: the workout has those exercises and targets.
- [x] Delete a day that has logged workouts: the dialog gives the count, and the workouts are still in History.
- [ ] With a day's workout open (close its screen first), edit that day: the workout is unchanged; the next start uses the edits.
- [x] Rename a day to another day's name: the reason shows under the box, and leaving keeps the old name.
- [ ] After editing by hand, import a Muse plan: the preview lists the differences, and the import does what it says.
- [x] Type a new name for a day, then swipe the sheet down: the new name is kept.
- [ ] Open a Muse file while the editor is open: the banner says it is waiting. Do it again after typing a new day name: the name is kept.
- [x] Remove a day's last exercise: the editor and the day screen still work, and the day screen says "No exercises yet".
- [ ] Turn on VoiceOver, then set the largest text size: every control in the editor can be read and used.

## Plan tab

**This week** shows Monday to Sunday with a tick under each day you trained, your body from the front and back, and one card per plan day.

- **Orange** on the body is what you trained this week, and a brighter orange means more sets: 1–4, 5–7, 8 or more. A **white outline** is what the next day trains.
- **Start** with the day's name (for example "Start Legs") starts the next day at once. The next day is the first one in your plan that you haven't done this week.
- Tap a card to see that day and what each exercise trains; you can start any day from there.
- Tap the week's dates for the **calendar**. It is also the calendar button on **History**.
- Tap the body for the **muscle map**, see below.

## Muscles

The app draws what each exercise mainly trains. Helper muscles are never lit, and if the app doesn't know an exercise, nothing is lit for it.

- **During a workout,** an exercise's drawing turns a little more orange with every set you tick.
- **After you finish,** a screen fills in the muscles you trained and shows your time, your sets and any new records. Tap anywhere to skip to the end. **Done** goes to the Plan tab, **See workout** opens the workout in History.
- **Back on the Plan tab,** the muscles that got a brighter orange fill in once, and then the outline draws itself around the next day's muscles.
- **Muscle map** (tap the body on Plan, or **Muscles** on Progress): the sets each muscle got **This week**, or the average a week over **4 weeks**. A brighter orange means more sets, as on Plan. The steps are only there to make it easy to see; they are not training advice.
- **History:** each workout has a small body with its muscles.

If you turn on **Reduce Motion** in the iPhone's Settings, colours change without moving.

### Manual test — slice 13

No separate session: after the update is on your phone, use the app as usual and notice these things.

- [ ] Your plan, history and backup are as before, there is no "Welcome", and the icon is orange.
- [ ] Before training, the **Start** button names the day you meant to do, and the ticks are under the days you trained.
- [ ] Each ticked set fills the drawing a little more, and logging is as quick as before.
- [ ] During a rest, the bar at the bottom and the line on the locked phone fill up, and the buttons are easy to hit.
- [ ] After **Finish**, the muscles you trained fill in, a tap skips to the end, and **Done** shows the Plan tab.
- [ ] On the Plan tab that day has a tick, "Next" has moved on, and the body is orange only where you trained.
- [ ] The drawing and words of each exercise match the muscle you feel. Tell Claude about any that looks wrong.
- [ ] The muscle map opens from the body on Plan, and its numbers look like your week.
- [ ] Tap the week's dates: the calendar shows your past workouts, and one opens when you tap it.
- [ ] In the gym's light, at your usual text size, the orange and the small words are easy to read, and nothing stutters.

## Exercise demos

On a day's screen, tap an exercise's row. Elsewhere, tap its muscle drawing (most have a small orange play mark). You see how to do it: a YouTube video, the main target, your best, 2 "Do this" tips, 2 "Avoid this" tips and "Find on YouTube".
The tips are in the app and work offline. The video needs internet, and is streamed: nothing is saved on the phone.
An exercise with no guide shows Muse's form cues instead, with no video.

### Adding an exercise's tips and video

The easy way: ask Claude Code to "add an exercise". It follows the project skill `.claude/skills/adding-an-exercise/SKILL.md`, which also covers the drawing and the tests. By hand:

1. Add an entry to `data/exercise-guides.json`:
   - `exercise`: the exercise's name as in the plan (capitals and outer spaces don't matter)
   - `do` and `avoid`: exactly 2 short tips each, researched rather than guessed
   - `youtubeVideoID`: the 11 characters after `watch?v=` in the video's address
2. Choose a video that shows the same exercise with correct form, allows embedding, is HD and short, and has healthy views.
   Prefer the channels already used. Watch it once, and check that it agrees with the tips.
3. Add the video to the table in `DATA_SOURCES.md`.
4. Add the exercise to `data/exercise-muscles.json`: the parts of the body it mainly trains, the words shown, how sure that is (`studied`, `usual` or `choice`) and the source.
5. Run `swift test` (see Tests). It checks that every exercise in `data/seed/plan.json` has 2 + 2 tips and a video ID, and is in the muscle list.
   A new exercise also has to be added to the lists and counts in the tests; the skill says where.

### Manual test — slice 5

Do these on the iPhone 13.

- [x] Every video plays, shows the right exercise and agrees with its tips (all 37).
- [x] The sheet opens from the day screen, an open workout card, a closed exercise, Add Exercise, Replace Exercise, Edit Day and History. The picture with the play mark opens only the sheet; the rest of its row still does what it did before.
- [x] In airplane mode the tips show and the video says it needs internet. "Try again" works once back online.
- [ ] With music playing, open the sheet and play a video: the music keeps going.
- [x] The phone locks by itself after the video ends.
- [ ] It also does after a pause, and after the sheet closes.
- [x] Open the sheet during a rest: "Rest over" still arrives, and the rest bar is right after closing.
- [x] "Find on YouTube" opens the right search.
- [ ] It does so for an exercise with no guide too.
- [x] The YouTube logo on a playing video opens that video in YouTube.
- [ ] Scroll until less than half of the video area shows, then tap Play video: it moves fully into view.
- [ ] Open a Muse file from Files while the sheet is open on a day: the sheet closes and the import preview appears.
- [x] Memory (25 Dec 2026, 17 videos: passed, numbers in `docs/slices/slice-5-handoff.md`): in Xcode choose Open Developer Tool → Instruments → **Activity Monitor**, pick the iPhone and press Record.
  Watch **Workout** and the **com.apple.WebKit.WebContent** processes while you open, play and close a video 20 times.
  After closing, the number of WebContent processes and the memory of both level off instead of growing each time.
  (Xcode's own memory gauge isn't enough: it shows only Workout, and the video plays in the WebContent processes.)
- [ ] VoiceOver and the largest text size work on the sheet and the exercise pictures.

### Manual test — one open exercise

- [x] Starting a workout opens only the first exercise. Ticking its last set closes it and opens the next.
- [x] Tapping a closed exercise opens it and closes the other; what you typed and ticked is still there.
- [x] Close the workout screen mid-exercise and resume: the exercise you were doing is open.
- [x] Remove, Replace, Move Up/Down and Add Exercise behave with one exercise open.
- [ ] Editing a finished workout from History shows every exercise open.

## Lock Screen rest timer

During a workout a live card on the Lock Screen shows the rest countdown, the next set and a Skip button, with a thin orange line that fills as the rest passes. When the rest ends, the card
changes to "Rest over" with the next set, and you hear or feel it once. There is no second notice below it. It also appears in the
Watch's Smart Stack, without our Watch app. If it doesn't appear, check that Live Activities are on for Workout in the iPhone's Settings.
iOS lets you swipe it away; the app puts it back the next time you open it. The end of the rest is still announced.
If the app can't use the card, an ordinary "Rest over" notification comes instead.

**Walks and other cardio:** type the minutes and tap **Start 15 min** under the row. The time counts down on the workout screen and on the card.
At the end you get one notice, "Walk done"; tick the row yourself. **Stop** offers to log the minutes you really did.
After a walk ends, its Start button stays away until you tick the row, so you can't start it again by mistake.
If you tap Finish with a walk you started but didn't log, the app asks about it first. If there are several, it asks about each one.

### On the Watch, with Apple's Workout app running

Set this once, on the Watch. Leave Apple's Workout app running as you always do.

1. Open **Settings → Smart Stack → Live Activities**. Switch on **Allow Live Activities** and **Auto-Launch Live Activities**.
   Both were already on in the Watch simulator, so there may be nothing to change.
2. Open **Settings → Display & Brightness → Always On**. Switch on **Always On**, then tap **Show Live Activities** and switch it on.
   If our Workout app is listed there, switch it on too.
3. Open **Settings → Workout** and leave **Low Power Mode** off. It turns off Always On and can delay notifications.

What to expect:

- **When a rest ends:** a tap on the wrist and a short alert with the next set. Often that is all you need. One tap on the alert opens the card.
- **When no app is open on the Watch:** the card opens by itself.
- **What stays as it is:** seeing the time left during a rest. Apple's Workout app stays in front, so you press the Digital Crown for the watch face,
  then turn it up to the card. We found no setting that keeps our card in front of Apple's Workout app.
- If the card ever takes the screen from Apple's Workout app, switch **Auto-Launch Live Activities** off. The card is then still in the Smart Stack
  (this comes from an article on MacRumors, not from Apple).

We haven't compared these settings on the real Watch. Apart from that last point, they come from Apple's pages:
[View Live Activities](https://support.apple.com/guide/watch/view-live-activities-bz1vx4mwqbw9/watchos) (where step 1 is),
[Always On](https://support.apple.com/en-us/105074) (step 2),
[Start a workout](https://support.apple.com/guide/watch/start-a-workout-apdd16e8761a/watchos) (step 3),
[Smart Stack](https://support.apple.com/guide/watch/see-widgets-in-the-smart-stack-apdecf142fb9/watchos) (turning the Crown) and, for what an alert does,
[Launching your app from a Live Activity](https://developer.apple.com/documentation/activitykit/launching-your-app-from-a-live-activity).
Apple's page doesn't name the two switches in step 1; we read their names in the Watch simulator (watchOS 27.3).

### Manual test — slice 12

Nothing to set up. Train as usual with the phone locked, and notice these things:

- [ ] When a rest ends, there is one notice, "Rest over", with the next set. You hear or feel it once.
- [ ] With the phone unlocked and another app open, you still notice the end of a rest, once.
- [ ] After Skip, nothing more comes for that rest.
- [ ] On the Watch you feel the end of the rest, and the time on the card can be read.
- [ ] On the treadmill, **Start 15 min** counts down, and at the end one notice says "Walk done".
- [ ] After you finish the workout, the card is gone and nothing more comes.

### Manual test — slice 7, Lock Screen timer

- [ ] Installing over the existing app keeps the plan and history.
- [x] Tick a set and lock the phone: the card shows the countdown and the right next set.
- [ ] Tap Skip on the locked phone: it changes to "Next" at once, the app doesn't open, and no "Rest over" comes later.
      (Skip works on the locked phone and on the Watch: user, 25 Dec 2026. Still to confirm: no "Rest over" comes later.)
- [ ] Let a rest run out with the phone locked: the card changes to "Rest over" with the next set, heard or felt once, with no second notification.
      Try it with the Watch on, with the Watch off, and with Apple's Workout app running on the Watch.
- [ ] Start a rest, leave the workout screen for another tab, and pull down Notification Centre as it ends: the countdown changes to "Rest over" by itself.
- [ ] −15 and +15 in the app move the card's countdown.
- [ ] Tap the card (not Skip): the workout opens. With the plan editor open, the editor stays.
- [ ] Swipe the card away mid-workout, then open the app: it is back, with the right time.
- [ ] Finish a workout, discard one, and use "Finish … and start …": the old card goes each time.
- [ ] Force-quit the app mid-rest and reopen it: one card, with the right time.
- [ ] Turn Live Activities off for Workout in Settings: the workout works as before. Turn them on again afterwards.
- [ ] In airplane mode the card still works.
- [ ] On the Watch: the countdown and next set are readable and match the phone; Skip works; changes made on the phone arrive;
      the card doesn't keep taking the screen from Apple's Workout app.
- [ ] VoiceOver reads the card and the Skip button.

## Progress

The Progress tab shows what got better in the last workout and since last month, how often you train, and your best for every exercise.
Its **Muscles** row opens the muscle map (see "Muscles").
Tap an exercise to see it over time. A record is a heavier set, or more reps at the same weight; exercises done without weight count total reps in one workout.
Warm-ups and sets without reps don't count.

**Body weight** is at the bottom of the tab: + adds an entry (the waist is optional), tapping one corrects it, and swiping it left deletes it.

All of it is worked out on the phone from what you logged, and works offline.

### Manual test — slice 7, Progress

- [ ] Installing over the existing app keeps the plan and history.
- [ ] The last workout, its records and the best sets match History.
- [ ] Edit a workout in History, then delete one: Progress follows both times.
- [ ] Pull-ups done without weight show total reps in one workout.
- [ ] Finish a workout: Progress shows it when you go there.
- [ ] On an exercise done at least twice, tap a point on the chart: the nearest one is picked, and its date and set show below.
- [ ] Scroll the exercise and body weight screens with the drag starting on the chart: they scroll.
- [ ] In Progress and History, dates from another year show their year; this year's don't.
- [ ] Add a body weight, correct it, then delete it: the row on the tab follows, and says "Add" once there are none.
- [ ] Type a wrong weight (like 5): the accepted range shows under it and Save is off.
- [ ] Open a Muse file from Files while the body weight form is open: the import opens after the form closes.
- [ ] In airplane mode all of it works.
- [ ] VoiceOver reads every card and chart, and never an estimated strength number.
- [ ] With the largest text size everything can be read and used.
- [ ] The tab opens without a pause.

## Apple Watch

The Watch app (`WorkoutWatch` scheme) shows the current set, the next set and the rest countdown. Start the workout on the iPhone,
then open Workout on the Watch. Tick on either device; the one you tick on sounds the end of the rest (a locked iPhone passes its alert to the Watch).
Out of the phone's reach the Watch keeps working and sends its ticks later.

It is **not yet embedded** in the iPhone app, because free signing needs the Watch registered first. Until then it only runs in the
Watch simulator. The steps to turn it on are in `docs/slices/slice-4-handoff.md`.

To see the screens without a phone, run the `WorkoutWatch` scheme with one of these launch arguments:
`-sampleWorkout`, `-sampleOneSided`, `-sampleBodyweight`, `-sampleCardio`, `-sampleLastSet`, `-sampleOffline`, `-sampleRest`, `-sampleRestEnding`,
`-sampleRestNextExercise`, `-sampleRestNoNext` or `-sampleRestOffline`.

### Manual test — slice 4, iPhone

- [x] Installing over the existing app keeps the plan and history.
- [x] Tick a set: the rest bar counts down, −15 / Skip / +15 work, and "Rest over" arrives with the phone locked.
- [x] With a workout open and untouched, the phone locks by itself as usual.

### Manual test — slice 4, Watch (needs the registered Watch)

- [ ] Tick a set on the phone, lock it, lower your wrist: exactly one buzz when the rest ends. Try with the Watch app open and closed.
- [ ] Tick a set on the Watch: one buzz on the wrist, with the phone locked and unlocked.
- [ ] Tick, edit, change the rest and finish on the phone: each shows on the Watch straight away.
- [ ] Tick on the Watch with the phone app in the background, then closed: the phone has the tick when you open it.
- [ ] Leave the phone behind, tick several sets, come back: they all arrive, with the right times.
- [ ] Pinch twice (Double Tap): it ticks the set, once.
- [ ] Turn the Crown on weight, reps and rest: it feels right and doesn't stutter.
- [ ] Do a full session: check the battery on both devices.
