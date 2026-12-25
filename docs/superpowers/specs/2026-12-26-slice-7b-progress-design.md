# Slice 7b, Progress: design

Waiting for the user's approval. The user chose layout A ("What got better") from the mockups on 2026-12-26.

## Why

After a workout the user wants to see whether they are getting stronger. Today they would have to compare History cards by hand.

Goals: say what improved in the last workout; show each exercise's best set over time; show workouts per week; keep body weight.
It has to be useful from the first weeks, when most exercises have been done once or twice.

Not goals: Apple Health, sharing or exporting, Watch or Home Screen views, calorie or volume charts, goals and targets.

It would be a failure if a number here disagreed with History, or if the tab got slow as history grows.

## What the user sees

### The Progress tab, top to bottom

1. **Last workout**: its title and date, then "2 new records" and one row per record: exercise, new best set, the best set before it, and the
   difference. Up to 4 rows, then "Show all". With none: "No new records". Tapping a row opens the exercise.
2. **Exercises**: one chip per plan day, in plan order. The last workout's plan day is selected at first, else the first day. Below it, that day's
   exercises in plan order: name, a small line, the record and its date. "Not done yet" when there is nothing. A last chip, "Other", appears only if
   exercises outside the current plan have been done.
3. **Workouts per week**: a bar for each of the last 8 weeks (Monday to Sunday), this week brightest, with the number above it. Every
   finished workout counts, including those outside the plan.
4. **Body weight**: the latest entry, a small line and "+ Add". Tapping the card opens the body weight screen.

With no finished workout, the first three parts are replaced by "Finish a workout and your progress shows up here". Body weight stays.
The Resume bar works here as on the other tabs.

### One exercise

- The record and its date, then a line chart of the best set's weight each time it was done. Tapping a point shows its date and set.
- "Every time": each workout with the exercise, newest first, with the best set, the change from the time before, and a "Record" tag where it was
  a record that day.
- Done once: "First time" and the set, no chart. Done twice or more: the chart.
- Exercises done without weight chart the reps instead.

### Body weight

- Latest entry, a chart (from two entries on) and a list, newest first. Waist shows in the list when it was entered.
- Adding: date (today, never in the future), weight (starts at the last one) and an optional waist. Tap a row to correct it, swipe to delete.
- Whenever the user likes; there are no reminders.

## Counting rules (shown to the user with the mockups)

- **Which sets:** ticked sets in finished workouts, without warm-ups. Drop sets count. Rows with no reps, or 0 reps, don't:
  a failed 100 kg × 0 must not become the record.
- **Best set:** the heaviest; at the same weight, the most reps. This is the rule History uses, and both must share one piece of code.
  History changes slightly to match: its best set also skips rows with no reps or 0 reps, and 0 kg reads "BW" there.
- **No weight:** an empty weight or 0 kg is bodyweight, and the most reps wins. If an exercise has both kinds, any weight beats none, and the
  chart shows weight with bodyweight as 0.
- **One-sided exercises:** left and right are separate rows; the better row is the best set.
- **Once per workout:** an exercise that appears twice in one workout gives one best set here. History keeps one line for each time
  it appears.
- **Record:** strictly better than every earlier workout, by start time. The first time isn't a record. Equalling a record isn't one: the date
  stays that of the first time it was reached.
- **Difference:** in kg if the weight changed ("+2.5 kg"), otherwise in reps ("+2 reps").
- **Treadmill and other cardio:** counted in workouts per week, but not listed and without records.

**Known limit, told to the user:** the chart shows weight only, so more reps at the same weight leaves the line flat. The list below it shows the change.

**Open question for the user:** the plan's note for Pull-Up says to track total reps. As written above, exercises without weight are judged by
the best single set. The alternative is the total over all sets of the workout, for the record, the difference and the chart.

## Approaches

1. **Work it out from the saved sets when the tab is shown (chosen).** Read only what is on screen: the last workout, the selected day's
   exercises (about 10) and 8 weeks of workouts. Edits and deletions are right by themselves, and the stored data doesn't change.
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
