# Workout (kp_movemate)

Personal iPhone + Apple Watch workout logger. SwiftUI + SwiftData, local-first, $0 to run.
Spec: `docs/spec.md`.

## Setup

1. Install the tools: Xcode 27, then `brew install xcodegen xcbeautify`.
2. Download the exercise thumbnails (personal use, git-ignored): `scripts/fetch-exercise-images.sh`
   (the app still builds without them and shows equipment icons instead).
3. Generate the Xcode project: `xcodegen` (run again after every change to `project.yml`).
4. Signing (once): add your Apple ID in Xcode → Settings → Accounts. Open `Workout.xcodeproj`,
   select the **Workout** target → Signing & Capabilities → Team → your Personal Team.
   Copy the 10-character ID that Xcode writes (`grep DEVELOPMENT_TEAM Workout.xcodeproj/project.pbxproj`)
   into `Local.xcconfig` (`cp Local.xcconfig.example Local.xcconfig` first), then run `xcodegen` again so it sticks.
   `Local.xcconfig` is git-ignored; never commit the Team ID.
5. Connect the iPhone, choose the **Workout** scheme and the iPhone, and press Run.
6. First install only: on the iPhone, Settings → General → VPN & Device Management → your Apple ID → Trust
   (and turn on Developer Mode if asked). Free signing expires after 7 days: press Run again to re-install.

## Tests

`cd Packages/WorkoutCore && swift test`

## Apple Watch

The Watch app (`WorkoutWatch` scheme) currently runs on its own in the Watch simulator. It is not yet embedded in the iPhone app,
because free signing needs the Watch registered first. See the "WATCH EMBEDDING" comment in `project.yml`.
