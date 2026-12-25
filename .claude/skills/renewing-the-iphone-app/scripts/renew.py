#!/usr/bin/env python3
"""Renew the 7-day free signing of the Workout app and reinstall it on the iPhone.

  python3 renew.py check                 show when the signing on this Mac expires; changes nothing
  python3 renew.py renew                 get new signing, rebuild, verify, install over the existing app
  python3 renew.py renew --this-branch   install what is checked out, even if it isn't a clean `main`

Xcode reuses a signing file ("provisioning profile") until it expires, so a plain reinstall doesn't move the
date. This sets the app's profiles aside so Xcode must ask Apple for new ones, and puts them back if anything
fails before the app is installed. It never uninstalls the app, so the data on the phone stays.
"""
import argparse
import fcntl
import json
import plistlib
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timedelta, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[4]
PROJECT = "Workout.xcodeproj"
SCHEME = "Workout"
BUNDLE_ID = "io.github.kartikeya0611.workout"  # extensions have their own profiles under this prefix
USER_DATA = Path.home() / "Library/Developer/Xcode/UserData"
PROFILES = USER_DATA / "Provisioning Profiles"  # Xcode 16 and later
ASIDE = USER_DATA / "Provisioning Profiles set aside by renew.py"
FRESH = timedelta(days=6)  # a new profile lasts 7 days


class Problem(Exception):
    """Something the user can act on."""


def run(*command, timeout=120):
    return subprocess.run([str(c) for c in command], cwd=ROOT, capture_output=True, text=True, timeout=timeout)


def read_profile(path):
    """(bundle ID, expiry) of a .mobileprovision file."""
    decoded = subprocess.run(["security", "cms", "-D", "-i", str(path)], capture_output=True).stdout
    plist = plistlib.loads(decoded)
    bundle_id = plist["Entitlements"]["application-identifier"].split(".", 1)[1]
    return bundle_id, plist["ExpirationDate"].replace(tzinfo=timezone.utc)


def app_profiles():
    """The app's own cached profiles, extensions included. Other apps' profiles are left alone."""
    found = []
    for path in sorted(PROFILES.glob("*.mobileprovision")):
        try:
            bundle_id, expiry = read_profile(path)
        except Exception:
            continue  # unreadable, so not known to be ours
        if bundle_id == BUNDLE_ID or bundle_id.startswith(BUNDLE_ID + "."):
            found.append((path, bundle_id, expiry))
    return found


def show(profiles):
    for bundle_id, expiry in sorted(profiles, key=lambda p: p[1]):
        left = (expiry - datetime.now(timezone.utc)).total_seconds() / 86400
        when = f"{expiry.astimezone():%a %d %b %Y %H:%M}"
        print(f"  {bundle_id}: {when} ({f'{left:.1f} days left' if left > 0 else 'EXPIRED'})")


def set_aside():
    """Copies first and then removes, so being stopped at any point loses nothing."""
    ours = app_profiles()
    copying = ASIDE.with_name(ASIDE.name + " (copying)")
    shutil.rmtree(copying, ignore_errors=True)
    copying.mkdir()
    for path, _, _ in ours:
        shutil.copy2(path, copying)
    copying.rename(ASIDE)  # from here on, put_back() can restore everything
    for path, _, _ in ours:
        path.unlink()


def put_back():
    """Undo set_aside(), also after a run that was killed. Safe to repeat: the copies go last."""
    if not ASIDE.is_dir():
        return
    old = {path.name for path in ASIDE.iterdir()}
    for name in old:
        shutil.copy2(ASIDE / name, PROFILES)
    for path, _, _ in app_profiles():
        if path.name not in old:
            path.unlink()  # new, but never installed: `check` would show a date the phone doesn't have
    shutil.rmtree(ASIDE)
    print("Put the old signing files back.")


def discard_old(renewed):
    """After the install: drop the old files, except those this build didn't replace (the Watch app, UI tests)."""
    done = ASIDE.with_name(ASIDE.name + " (done)")
    shutil.rmtree(done, ignore_errors=True)
    ASIDE.rename(done)  # from here on, put_back() has nothing to undo
    for path in done.iterdir():
        if read_profile(path)[0] not in renewed:
            shutil.copy2(path, PROFILES)
    shutil.rmtree(done, ignore_errors=True)


def require_unlocked_mac():
    # On a locked Mac xcodebuild can't read the Apple ID from the keychain, and may sign Xcode out of it.
    if '"IOConsoleLocked" = Yes' in run("ioreg", "-n", "Root", "-d1").stdout:
        raise Problem("The Mac is locked. Unlock it and run this again.")


def require_finished_work():
    branch = run("git", "branch", "--show-current").stdout.strip()
    if branch != "main" or run("git", "status", "--porcelain").stdout.strip():
        raise Problem(
            f"Not a clean `main` (on `{branch}`): this would install unfinished work on the phone. "
            "Switch to main, or use --this-branch if that is what the user wants."
        )


def find_iphone():
    with tempfile.NamedTemporaryFile(suffix=".json") as out:
        run("xcrun", "devicectl", "list", "devices", "--json-output", out.name)
        devices = json.load(open(out.name))["result"]["devices"]
    phones = [
        d for d in devices
        if d["hardwareProperties"].get("reality") == "physical" and d["hardwareProperties"].get("deviceType") == "iPhone"
    ]
    if len(phones) != 1:
        raise Problem(
            "No iPhone found. Plug it in, unlock it and tap Trust." if not phones
            else f"Found {len(phones)} iPhones. Disconnect the others."
        )
    udid = phones[0]["hardwareProperties"]["udid"]
    # Asks the phone itself: a paired phone is listed even when it can't be reached.
    if run("xcrun", "devicectl", "device", "info", "details", "--device", udid).returncode != 0:
        raise Problem("The iPhone can't be reached. Plug it in and unlock it.")
    return udid


def build(work, udid):
    generated = run("xcodegen")
    if generated.returncode != 0:
        raise Problem("xcodegen failed:\n" + generated.stderr.strip())
    # A new derived-data folder every time: an incremental build swaps in the new profile without signing
    # the app again, which leaves an invalid signature.
    result = run(
        "xcodebuild", "build", "-project", PROJECT, "-scheme", SCHEME, "-destination", f"id={udid}",
        "-derivedDataPath", work / "derived", "-allowProvisioningUpdates", timeout=900,
    )
    if result.returncode != 0:
        errors = sorted(set(re.findall(r"error: .*", result.stdout + result.stderr)))
        raise Problem("The build failed:\n" + "\n".join(errors[:10] or [result.stdout[-1500:]]))
    return work / f"derived/Build/Products/Debug-iphoneos/{SCHEME}.app"


def verify(app):
    """The app's profiles, once the signature is valid and every one of them is new."""
    signature = run("codesign", "--verify", "--deep", "--strict", app)
    if signature.returncode != 0:
        raise Problem("The built app's signature isn't valid:\n" + signature.stderr.strip())
    profiles = [read_profile(p) for p in app.rglob("embedded.mobileprovision")]
    if not profiles or min(expiry for _, expiry in profiles) < datetime.now(timezone.utc) + FRESH:
        show(profiles)
        raise Problem("Apple didn't give new signing for every part of the app.")
    return profiles


def install(app, udid):
    problem = ""
    for attempt in range(5):  # the connection to the phone sometimes drops
        if attempt:
            time.sleep(6)
        try:
            result = run("xcrun", "devicectl", "device", "install", "app", "--device", udid, app, timeout=180)
        except subprocess.TimeoutExpired:
            problem = "The iPhone didn't answer."
            continue
        if result.returncode == 0:
            return
        problem = (result.stderr or result.stdout).strip()[-600:]
    raise Problem("The install failed 5 times:\n" + problem)


def opens(udid):
    try:
        return run("xcrun", "devicectl", "device", "process", "launch", "--device", udid, BUNDLE_ID).returncode == 0
    except subprocess.TimeoutExpired:
        return False


def renew(this_branch):
    require_unlocked_mac()
    if not this_branch:
        require_finished_work()
    put_back()  # left over if an earlier run was killed
    udid = find_iphone()
    print("Installing:", run("git", "log", "-1", "--format=%h %s").stdout.strip())
    work = Path(tempfile.mkdtemp(prefix="renew-workout-"))
    try:
        set_aside()
        print("Building with new signing (about a minute)...")
        app = build(work, udid)
        profiles = verify(app)
        print("Installing on the iPhone...")
        install(app, udid)
        discard_old({bundle_id for bundle_id, _ in profiles})
    finally:
        put_back()
        shutil.rmtree(work, ignore_errors=True)
    print("Installed. " + ("The app opens." if opens(udid) else "Couldn't open it from here: unlock the iPhone and open it once."))
    print("Signing now expires:")
    show(profiles)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("command", choices=["check", "renew"])
    parser.add_argument("--this-branch", action="store_true")
    args = parser.parse_args()
    for stop in (signal.SIGTERM, signal.SIGHUP):
        signal.signal(stop, lambda *_: sys.exit("Stopped."))  # so `finally` still runs
    lock = open(Path(tempfile.gettempdir()) / "renew-workout.lock", "w")
    try:
        if args.command == "renew":
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                raise Problem("Another renewal is running. Wait for it to finish.")
            renew(args.this_branch)
        elif ASIDE.is_dir():
            print("A renewal is running or was stopped halfway. If none is running, run `renew` again.")
        elif profiles := app_profiles():
            print("Signing expires (from this Mac's last build):")
            show([(bundle_id, expiry) for _, bundle_id, expiry in profiles])
        else:
            print("No signing files for the app on this Mac. Run `renew`.")
    except Problem as problem:
        sys.exit(f"NOT RENEWED. {problem}")
    except subprocess.TimeoutExpired as timeout:
        sys.exit(f"NOT RENEWED. This took too long and was stopped: {' '.join(timeout.cmd[:3])}")


if __name__ == "__main__":
    main()
