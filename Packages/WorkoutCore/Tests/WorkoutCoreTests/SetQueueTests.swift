import Foundation
import Testing
@testable import WorkoutCore

struct SetQueueTests {
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    private var t1: Date { t0.addingTimeInterval(60) }
    private var t2: Date { t0.addingTimeInterval(120) }

    /// An exercise with `rows` plain strength sets; `ticked` maps a row's position to when it was done.
    private func slot(_ name: String, ticked: [Int: Date] = [:], rows: Int = 3) -> WorkoutSnapshot.Slot {
        WorkoutSnapshot.Slot(
            id: UUID(), exerciseID: UUID(), name: name, kind: .strength, sortOrder: 0,
            targetSets: rows, repRangeLow: 8, repRangeHigh: 12, restSeconds: 90, notes: "",
            rows: (0..<rows).map { index in
                WorkoutSnapshot.Row(
                    id: UUID(), number: index + 1, setCount: rows, setIndex: index, rowOrder: index,
                    type: .normal, side: nil, values: SetValues(weightKg: 70, reps: 10),
                    completedAt: ticked[index]
                )
            }
        )
    }

    /// The first set of a one-sided exercise: an unticked left row and right row.
    private func pairSlot() -> WorkoutSnapshot.Slot {
        var pair = slot("A", rows: 2)
        for (index, side) in [Side.left, .right].enumerated() {
            pair.rows[index].side = side
            pair.rows[index].number = 1
            pair.rows[index].setIndex = 0
            pair.rows[index].setCount = 3
        }
        return pair
    }

    @Test func startsAtTheFirstRow() {
        let slots = [slot("A"), slot("B")]
        #expect(SetQueue.current(in: slots)?.row.id == slots[0].rows[0].id)
        #expect(SetQueue.next(in: slots)?.row.id == slots[0].rows[1].id)
    }

    @Test func staysWithTheExerciseTickedLast() {
        let slots = [slot("A", ticked: [0: t0]), slot("B"), slot("C", ticked: [0: t1])]
        #expect(SetQueue.current(in: slots)?.row.id == slots[2].rows[1].id)
    }

    @Test func returnsToTheFirstUnfinished() {
        let slots = [slot("A", ticked: [0: t0]), slot("B"), slot("C", ticked: [0: t1, 1: t2, 2: t2])]
        #expect(SetQueue.current(in: slots)?.row.id == slots[0].rows[1].id)
    }

    @Test func equalTickTimesPreferTheLaterExercise() {
        let slots = [slot("A", ticked: [0: t0]), slot("B", ticked: [0: t0])]
        #expect(SetQueue.current(in: slots)?.row.id == slots[1].rows[1].id)
    }

    @Test func skippedWarmUpDoesNotBlock() {
        var exercise = slot("A", ticked: [1: t0])
        exercise.rows[0].type = .warmup
        #expect(SetQueue.current(in: [exercise])?.row.id == exercise.rows[2].id)
    }

    @Test func skippedRowIsOfferedLast() {
        let exercise = slot("A", ticked: [0: t0, 2: t1])
        #expect(SetQueue.current(in: [exercise])?.row.id == exercise.rows[1].id)
    }

    @Test(arguments: [
        ([], nil),
        ([false, false, false], 0),
        ([true, false, false], 1),
        ([false, true, false], 2),
        ([true, false, true], 1),
        ([true, true, true], nil),
    ] as [([Bool], Int?)])
    func nextRowOfAnyRows(ticked: [Bool], next: Int?) {
        #expect(SetQueue.nextRow(in: ticked, isTicked: \.self) == next)
    }

    @Test func leftThenRight() {
        var pair = pairSlot()
        pair.rows[0].completedAt = t0
        #expect(SetQueue.current(in: [pair])?.title == "Set 1 of 3 · R")
    }

    @Test func nextCrossesToAnotherExercise() {
        let slots = [slot("A", ticked: [0: t0, 1: t1]), slot("B")]
        #expect(SetQueue.next(in: slots)?.nextLabel == "Set 1 · B")
    }

    @Test func nextIsReturnedWithoutThePretendTick() {
        let slots = [slot("A")]
        #expect(SetQueue.next(in: slots)?.slot == slots[0])
    }

    @Test func nothingLeft() {
        let slots = [slot("A", ticked: [0: t0, 1: t1, 2: t2])]
        #expect(SetQueue.current(in: slots) == nil)
        #expect(SetQueue.next(in: slots) == nil)
    }

    @Test func lastRowHasNoNext() {
        let slots = [slot("A", ticked: [0: t0, 1: t1])]
        #expect(SetQueue.current(in: slots) != nil)
        #expect(SetQueue.next(in: slots) == nil)
    }

    @Test(arguments: [
        (SetType.normal, Side?.none, "Set 2 of 3", "Set 2 · A"),
        (.normal, .left, "Set 2 of 3 · L", "Set 2 L · A"),
        (.normal, .right, "Set 2 of 3 · R", "Set 2 R · A"),
        (.warmup, nil, "Warm-up", "Warm-up · A"),
        (.drop, nil, "Drop set", "Drop set · A"),
        (.drop, .left, "Drop set · L", "Drop set · A"),
    ])
    func rowNames(type: SetType, side: Side?, title: String, nextLabel: String) {
        var exercise = slot("A", ticked: [0: t0])
        exercise.rows[1].type = type
        exercise.rows[1].side = side
        let queued = QueuedSet(slot: exercise, row: exercise.rows[1])
        #expect(queued.title == title)
        #expect(queued.nextLabel == nextLabel)
    }

    @Test(arguments: [
        (ExerciseKind.strength, SetValues(weightKg: 70, reps: 10), "70 kg × 10"),
        (.strength, SetValues(weightKg: 72.5, reps: 8), "72.5 kg × 8"),
        (.strength, SetValues(reps: 12), "BW × 12"),
        (.strength, SetValues(weightKg: 70), "70 kg × –"),
        (.cardio, SetValues(durationMinutes: 15, speedKmh: 5.5, inclinePercent: 10), "15 min · 5.5 km/h"),
        (.cardio, SetValues(durationMinutes: 15), "15 min · – km/h"),
        (.cardio, SetValues.empty, "– min · – km/h"),
    ])
    func valuesText(kind: ExerciseKind, values: SetValues, text: String) {
        var exercise = slot("A", rows: 1)
        exercise.kind = kind
        exercise.rows[0].values = values
        #expect(QueuedSet(slot: exercise, row: exercise.rows[0]).valuesText == text)
    }
}
