# One open exercise at a time: design

Approved by the user from mockups on 2026-12-25, after trying slice 5 on the iPhone.

## Why

Starting a workout showed every exercise with its full set table: a long list in which the exercise being done didn't stand out.

## Behaviour (live workout)

- One exercise is open, with its set table. The others are closed to one line: picture, name and sets done ("0/3", or "3/3 ✓" when finished).
- On opening the screen, the open one is the exercise holding the set to do now, by the rule the rest bar and the Watch already use (`SetQueue`).
- Ticking the last set of the open exercise closes it and opens the current one by the same rule: normally the first unfinished exercise in order.
- Tapping a closed exercise opens it and closes the other. Typed values and ticks stay.
- An exercise finished on the Watch while a different one is open on the phone doesn't change what is open.
- Removing the open exercise opens the current one. Moving it up or down keeps it open.
- An exercise added while others are unfinished starts closed, at the bottom.
- When every set is ticked, nothing is open. Any exercise can be tapped open again to correct it.
- Finished exercises stay at the top, as before.
- "Next" on the keyboard stops at the open exercise's last box and closes the keyboard.

Editing a finished workout from History still shows every exercise open.

## Approaches

1. **One at a time (chosen).** Short list, and the current exercise stands out.
2. **Tapped exercises stay open until closed.** Handy for alternating between two exercises, but the list gets long again.

## Built as

`OpenExercise` in WorkoutCore holds the rule and is unit tested. `ActiveWorkoutView` keeps the open exercise's ID and `ClosedExerciseRow` replaces `FoldedExerciseRow`. No data-model change.
