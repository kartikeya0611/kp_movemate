---
name: renewing-the-iphone-app
description: Use when the user asks to renew, re-sign, reinstall or extend the Workout app on the iPhone, asks when it expires, or reports that it won't open, "is no longer available" or "Unable to Verify App", or when a reinstall kept the old expiry date.
---

# Renewing the iPhone app

Free Apple signing lasts 7 days, then the app stops opening. Its data stays, as long as the app is never deleted.
**A plain reinstall doesn't renew:** Xcode reuses the old signing file until it expires. The script gets a new one.

## Steps

1. The Mac is unlocked and stays unlocked. The iPhone is unlocked, and plugged in or on the same Wi-Fi.
2. No workout is in progress on the phone: installing closes the app. If one is, wait until it's finished.
3. Run, from the repo root:

   ```bash
   python3 .claude/skills/renewing-the-iphone-app/scripts/renew.py renew   # usually a minute; use a 10-minute timeout
   ```

4. Tell the user the **earliest** date it prints. The app and its Lock Screen card expire separately.

For "when does it expire?", run it with `check` instead of `renew`. It changes nothing.

A request to renew or reinstall covers replacing the old signing files. If the user only reports a problem or asks for
the date, tell them and offer to renew. Renew when 2 days or fewer are left; more often gains nothing.

## When it says NOT RENEWED

Nothing is lost: the old signing files are put back, now or at the next run. Fix the cause, then run it again.

| Message | What to do |
|---|---|
| Not a clean `main` | Installs unfinished work otherwise. Tell the user what is uncommitted or unmerged; don't stash or switch unasked. `--this-branch` only if the user wants that version on the phone |
| The Mac is locked | Ask the user to unlock it. Building while locked can sign Xcode out of the Apple ID |
| iPhone can't be reached, or none found | Unlock it, plug it in, tap Trust |
| No Accounts, invalid credentials | The user signs in again: Xcode → Settings → Accounts |
| Install failed 5 times, or took too long | Replug the cable, unlock the phone, run again |
| Signature isn't valid, or no new signing for every part | Run it once more. If it repeats, show the user the message and stop |
| `errSecInternalComponent`, or a keychain window | The user enters the Mac login password and chooses Always Allow |
| Maximum App ID limit | Free accounts get 10 new App IDs in 7 days. Wait; don't change the bundle ID |

If the app is installed but iOS says the developer isn't trusted: iPhone Settings → General → VPN & Device Management.

## Never

- Delete the app from the phone to fix signing. That deletes every logged workout.
- Build by hand into an old build folder after swapping signing files. The app isn't signed again and its signature is invalid.
- Commit signing files, the Team ID or the phone's ID. The repo is public.
