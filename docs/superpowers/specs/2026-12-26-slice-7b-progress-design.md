# Slice 7b, Progress: design

Approved by the user on 2026-12-26. They chose "last workout first" with MoveMate's "You vs you" added, and the exercise screen
with buttons, after comparing ideas from Hevy, Strong, Fitbod, Gravl and MoveMate. They asked for a clean screen that is easy to understand.

## Why

After a workout the user wants to see whether they are getting stronger. Today they would have to compare History cards by hand.

Goals: say what improved in the last workout; show each exercise's best set over time; show workouts per week; keep body weight.
It has to be useful from the first weeks, when most exercises have been done once or twice.

Not goals: Apple Health, sharing or exporting, Watch or Home Screen views, calorie or volume charts, goals and targets, streaks,
strength scores, muscle recovery, sets per muscle, pinned charts.

It would be a failure if a number here disagreed with History, or if the tab got slow as history grows.

## What the user sees

**The rule for every screen (user's decision): clean, and nothing that needs explaining.** One idea per card, plain words, no formulas, scores
or estimated numbers. Details are one tap away. If something is unclear, it is removed rather than explained.

**Dates, in Progress and History:** this year's read "24 Dec"; a date in any other year also shows its year, "24 Dec 2025", in the order the phone's language uses.
VoiceOver follows the same rule. The labels under a chart stay short: they get a year only when the chart covers a year or more.
(Added at the user's request while building.)

### The Progress tab, top to bottom

1. **Last workout**: its title and date, then "2 new records" and a row per record: exercise, best set, difference. Up to 3 rows, then "Show all".
   With none: "No new records" and "9 exercises done". Tapping a row opens the exercise.
2. **Since last month**: the 3 exercises that improved most, each with one number ("+5 kg"). Hidden while nothing can be compared. Tapping
   a row opens the exercise.
3. **Workouts per week**: a bar for each of the last 8 weeks (Monday to Sunday), this week brightest, with the number above it. Every
   finished workout counts, including those outside the plan. Weeks with none have no bar.
4. **Two links**: "All exercises" and "Body weight" (with the latest weight, or "Add").

With no finished workout, parts 1 to 3 and "All exercises" are replaced by "Finish a workout and your progress shows up here".
The Resume bar works here as on the other tabs.

### All exercises

One chip per plan day that has a strength exercise, in plan order; the last workout's day is selected at first, else the first day.
Below it, that day's exercises in plan order, each with its record or "Not done yet". A last chip, "Other", appears only if exercises outside the current plan have been done.

### One exercise

- "Your best", with its date, then one chart with two buttons, then every time it was done, newest first, with the best set and a "Record" tag.
- **With weight:** *Strength* (selected at first) and *Weight*. Strength combines weight and reps, so more reps at the same weight lifts the line.
  Its value is an estimate, so it is never shown: the chart has no scale, and the line below says "Goes up when you lift more or do more reps."
- **Without weight:** *Total reps* (selected at first) and *Best set*.
- Tapping a point shows its date and the real set or reps.
- Done once: "First time" and the set, no chart or buttons. Done twice or more: the chart.

### Body weight

- Latest entry, a chart (from two entries on) and a list, newest first. Waist shows in the list when it was entered.
- Adding: date (today, never in the future), weight (starts at the last one) and an optional waist. Tap a row to correct it, swipe to delete.
- Whenever the user likes; there are no reminders.

## Counting rules (shown to the user with the mockups)

- **Which sets:** ticked sets in finished workouts, without warm-ups. Drop sets count. Rows with no reps, or 0 reps, don't:
  a failed 100 kg × 0 must not become the record.
- **Best set:** the heaviest; at the same weight, the most reps. This is the rule History uses, and both must share one piece of code.
  History changes slightly to match: its best set also skips rows with no reps or 0 reps, and 0 kg reads "BW" there.
- **No weight:** an empty weight or 0 kg is bodyweight. An exercise only ever done without weight is judged by its **total reps in one workout**
  (the plan's note for Pull-Up asks for this). Once it has been done with weight, it is judged by weight like any other, and workouts
  without weight stay in the list but not in the chart.
- **One-sided exercises:** left and right are separate rows; the better row is the best set. For total reps, both rows count.
- **Once per workout:** an exercise that appears twice in one workout gives one best set here. History keeps one line for each time
  it appears.
- **Record:** strictly better than every earlier workout, by start time. The first time isn't a record. Equalling a record isn't one: the date
  stays that of the first time it was reached.
- **Difference:** in kg if the weight changed ("+2.5 kg"), otherwise in reps ("+2 reps").
- **Treadmill and other cardio:** counted in workouts per week, but not listed and without records.
- **Since last month:** the best of the last 30 days against the best of the 30 days before. Both must exist and the newer must be better.
  Whether an exercise counts as done with weight is judged from these 60 days, so no older history is read.
  Sorted by the relative gain in strength (without weight: in total reps).
- **Strength** is weight × (1 + reps ÷ 30), the common Epley formula, of the set where it is highest that day. It draws a line and sorts; it never
  decides a record. A record can therefore come with a small dip in the line (55 × 10 after 52.5 × 12).

## Approaches

1. **Work it out from the saved sets when the tab is shown (chosen).** Read only what is on screen: the last workout and its exercises, the
   last 60 days, and one exercise or plan day when opened. Edits and deletions are right by themselves, and the stored data doesn't change.
2. **Read all history each time.** Less code, but slower and heavier on memory with every month.
3. **Store records as they happen.** Fastest to show, but it changes the stored data and has to be corrected after every edit, deletion,
   import and undo. A missed case shows a wrong record.

Swift Charts, Apple's own framework, draws the charts. No new dependency and no data-model change: `BodyMetric` is already stored.

## How it works

- **Calculations** live in WorkoutCore with unit tests: best set, records, differences, weekly counts. Input is saved models; output is plain values.
- **Screens hold only those plain values**, not workouts or sets. So a workout deleted, or an import undone, while Progress is open can't crash it.
- **Refreshing:** when the tab or screen appears, after every save while it is visible, and at midnight for "this week". Progress is hidden most of
  the time, and then does nothing.
- If an open exercise is deleted from the library, its screen says so.
- A failed read is logged and shows a short message, not an empty tab that looks like lost history.
- All of it works in airplane mode.

## Left to the builder (my calls, open to change)

- The exercise chart shows the latest 30 times, spaced by real dates; the list shows all.
- Accepted weight 20 to 300 kg, waist 30 to 200 cm. Several entries on one day are allowed.
- No waist chart.
- An exercise's progress doesn't open from History: tapping a name there already shows how to do the exercise.
- VoiceOver reads each chart as text, and every charted number is also in a list or label.

## Tests

- Unit tests for every counting rule, for 0, 1 and 2 workouts, and for the numbers after an edit, a deletion and an undone import.
- A UI test: finish a workout, open Progress, see it; add, correct and delete a body weight.
- On the iPhone: the numbers match History, the tab opens without a pause, and VoiceOver reads it.
