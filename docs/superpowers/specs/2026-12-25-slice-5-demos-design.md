# Slice 5 design: exercise demos

Brief: `docs/slices/slice-5-brief.md`. Date: 2026-12-25. Approved by the user on 2026-12-25, after seeing a mockup of the sheet and the places to tap.

## Why

The user reads an exercise name in the gym and sometimes isn't sure what it is. One tap should answer that. The do's and don'ts come first; the video is extra help, played only when wanted.

## Goals

- One tap on any exercise opens its sheet, on every screen that lists exercises.
- The tips show at once, with or without internet.
- The video plays inside the app after one tap on "Play video".
- Music, the rest timer and auto-lock behave as they did before.

**Not in this slice:** stored clips, demos on the Watch, new exercises, separate exercises per equipment variant, any data-model change.

**It has failed if** the sheet waits for the network, opening it stops the user's music, or it turns into a web browser.

## Approaches

| | How | Trade-off |
|---|---|---|
| **A. Load the player on tap (chosen by the user)** | The sheet shows a "Play video" button; YouTube's player is created only when it is tapped | No data or web-view memory used when only reading tips. A short wait after the tap |
| B. Load the player with the sheet | YouTube's own preview and play button appear straight away | Slightly less to build, but costs data and memory on every visit, and shows an error area with no signal |

## The sheet

Top to bottom, scrolling if needed:

1. Picture, name, target muscles, and "per side" where it applies.
2. **Do this:** 2 tips.
3. **Avoid this:** 2 tips.
4. **Video:** a 16:9 area with a "Play video" button and a note that it needs internet.
5. **Find on YouTube** button.

What it shows when something is missing:

| Case | Shown |
|---|---|
| Exercise is in the guide file | Its 2 + 2 tips and its video |
| Not in the guide file | Its form cues under "Do this", no "Avoid this", no video area |
| Not in the guide file and no form cues | Name, picture and "Find on YouTube" |

## Where it opens

| Screen | Tap |
|---|---|
| Day screen | Anywhere on the exercise's row (nothing else there is tappable) |
| Workout, open card (also when editing a past workout) | The picture or name |
| Workout, finished folded row | The picture; the rest of the row still folds and unfolds |
| Add / Replace Exercise list | The picture; the row still picks the exercise |
| Plan editor, Edit Day list | The picture (new in this list); the row still opens sets and rest |
| History, a finished workout | The picture (new here) or the name |

**Play mark (changed 2026-12-25, after the user tried the app).** Nothing showed that a name could be tapped, so every picture that opens the sheet carries a small lime play mark in its corner. It replaces the ⓘ buttons of the first version. The user chose it from mockups over a labelled button, a small ⓘ and the words "How to". It also shows on exercises without a video, whose sheet still has "Find on YouTube".

An exercise that was deleted from the library has no sheet. Each picture button has a VoiceOver label such as "How to do Lat Pulldown" and a touch area of at least 44 points.

## Playing the video

- Tapping "Play video" creates the player. It starts by itself, **muted**, inside the sheet. YouTube's own controls handle sound, pause and full screen.
- It plays **once** and stops. YouTube's replay button plays it again. It doesn't repeat, so the screen can lock as usual afterwards.
- While it loads, a spinner shows for at most 10 seconds.
- If it fails or times out, the player is replaced by a plain message: "This video needs internet." or "This video isn't available any more." A "Try again" button appears where retrying could help. The tips and "Find on YouTube" stay put.
- Closing the sheet stops the video and frees the player.
- Links tapped inside the player open in the YouTube app or Safari, never in the sheet.

"Find on YouTube" opens a YouTube search for the exercise's name, in the YouTube app if installed, otherwise Safari.

## How it is built

- **Tips file:** `data/exercise-guides.json` is added to the app through `project.yml`.
- **WorkoutCore (unit tested):** reads the guide file, finds a guide by name (ignoring case and outer spaces, using `NameKey`), falls back to form cues, and builds the search link.
- **The sheet takes a copy of the exercise's details**, not the database object. If the exercise is removed or replaced while the sheet is open, nothing can crash.
- **The screen owns the sheet, not the row.** In a workout, a card that folds while the sheet is open would otherwise close it.
- **Player:** Apple's `WKWebView`, wrapped for SwiftUI, loading a small page that uses YouTube's official IFrame Player API. The newer SwiftUI `WebView` has no documented setting to let a video start without a second tap inside the page, so it isn't used.
- **Muting** goes through the player API (`mute()`), because YouTube documents no "start muted" link setting.
- **YouTube's rules:** at least 200×200 points, nothing drawn over the player, playback starts only when the player is visible, no Picture in Picture or background play, and a temporary web store, so no cookies or files are kept.

## Privacy

YouTube receives the video ID and what any web page sees, such as the IP address. "Find on YouTube" sends the exercise's name, as a YouTube search. No workout data is sent.

YouTube also requires the app to identify itself, and its documented format is the app's bundle ID. Ours is `io.github.kartikeya0611.workout`, which contains the user's GitHub username. The user approved sending it (2026-12-25).

## Testing

- **First step, before the sheet is built:** play one video on the iPhone, with music on. If it can't play inside the app, stop and return to the user.
- **Unit tests:** guide lookup, form-cue fallback, search link (including names with symbols), and exactly 2 + 2 tips and a video ID for every exercise in `plan.json`.
- **UI test, no internet needed:** the sheet opens from the day screen and from a workout, and shows its tips.
- **iPhone:** all 36 videos against their tips; airplane mode; music; auto-lock after the video ends, is paused and the sheet closes; a rest running out behind the sheet; memory over 20 opens and closes; VoiceOver and largest text.

## Left to the builder

Exact spacing, icons and wording, within the existing `Theme`.
