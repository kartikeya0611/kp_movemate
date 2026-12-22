# Workout (kp_movemate)

Personal iPhone + Apple Watch workout logger. SwiftUI + SwiftData, local-first, $0 to run.
Spec: `docs/spec.md`.

## Setup

1. Install the tools: Xcode 27, then `brew install xcodegen xcbeautify`.
2. Download the exercise thumbnails (personal use, git-ignored): `scripts/fetch-exercise-images.sh`
   (the app still builds without them and shows equipment icons instead).
3. Signing: `cp Local.xcconfig.example Local.xcconfig`, then put your Team ID in it
   (Xcode → Settings → Accounts → your Apple ID → Personal Team).
4. Generate the Xcode project: `xcodegen` (run again after every change to `project.yml`).
5. Open `Workout.xcodeproj`, choose the **Workout** scheme and your iPhone, and press Run.

## Tests

`cd Packages/WorkoutCore && swift test`

## Apple Watch

The Watch app (`WorkoutWatch` scheme) currently runs on its own in the Watch simulator. It is not yet embedded in the iPhone app,
because free signing needs the Watch registered first. See the "WATCH EMBEDDING" comment in `project.yml`.
