import Foundation
import Testing
@testable import WorkoutCore

struct ValueDisplayTests {
    private func queued(
        _ values: SetValues, kind: ExerciseKind = .strength, side: Side? = nil, slotID: UUID = UUID()
    ) -> QueuedSet {
        let row = WorkoutSnapshot.Row(
            id: UUID(), number: 1, setCount: 3, setIndex: 0, rowOrder: 0, type: .normal, side: side, values: values
        )
        let slot = WorkoutSnapshot.Slot(
            id: slotID, exerciseID: nil, name: "Seated Cable Row", kind: kind, sortOrder: 0, targetSets: 3,
            repRangeLow: 8, repRangeHigh: 12, restSeconds: 90, notes: "", rows: [row]
        )
        return QueuedSet(slot: slot, row: row)
    }

    @Test func eachKindHasItsOwnNumbers() {
        #expect(queued(.empty).fields == [.weight, .reps])
        #expect(queued(.empty, kind: .cardio).fields == [.minutes, .speed, .incline])
    }

    @Test(arguments: [
        (ValueField.weight, "102.5", "kg", "102.5 kg"),
        (.reps, "12", "reps", "12 reps"),
        (.minutes, "15", "min", "15 min"),
        (.speed, "5.6", "km/h", "5.6 km/h"),
        (.incline, "6.5", "%", "6.5 %"),
    ])
    func numbersAreShownWithTheirUnit(field: ValueField, text: String, unit: String, spoken: String) {
        let set = queued(SetValues(
            weightKg: 102.5, reps: 12, durationMinutes: 15, speedKmh: 5.6, inclinePercent: 6.5
        ))
        #expect(set.text(for: field) == text)
        #expect(set.unit(for: field) == unit)
        #expect(set.spokenText(for: field) == spoken)
    }

    @Test func noWeightIsBodyweight() {
        let set = queued(.empty)
        #expect(set.text(for: .weight) == "BW")
        #expect(set.unit(for: .weight) == nil)
        #expect(set.spokenText(for: .weight) == "Bodyweight")
    }

    @Test(arguments: [ValueField.reps, .minutes, .speed, .incline])
    func aMissingNumberIsADash(field: ValueField) {
        let set = queued(.empty)
        #expect(set.text(for: field) == "–")
        #expect(set.unit(for: field) != nil)
        #expect(set.spokenText(for: field) == "Empty")
    }

    @Test func theNextSetNamesItsExerciseOnlyWhenItIsAnother() {
        let slotID = UUID()
        let set = queued(.empty, side: .right, slotID: slotID)
        #expect(set.detail(after: slotID) == "Set 1 of 3 · R")
        #expect(set.detail(after: UUID()) == "Set 1 R · Seated Cable Row")
        #expect(set.detail(after: nil) == "Set 1 R · Seated Cable Row")
    }

    @Test func theExerciseContinuesOnlyFromOneOfItsOwnSets() {
        let done = queued(.empty)
        var slot = done.slot
        var nextRow = done.row
        nextRow.id = UUID()
        slot.rows.append(nextRow)
        let next = QueuedSet(slot: slot, row: nextRow)
        #expect(next.slotID(ifContinuingFrom: done.row.id) == slot.id)
        #expect(next.slotID(ifContinuingFrom: UUID()) == nil)
    }

    @Test func theCardioLineNamesAnotherExerciseFirst() {
        let slotID = UUID()
        let walk = queued(
            SetValues(durationMinutes: 5, speedKmh: 4, inclinePercent: 0), kind: .cardio, slotID: slotID
        )
        #expect(walk.line(after: UUID()) == "Next: Seated Cable Row · 5 min")
        #expect(walk.line(after: slotID) == "Next: 5 min · 4 km/h")
        #expect(queued(SetValues(weightKg: 55, reps: 12)).line(after: UUID()) == "Next: Seated Cable Row · 55 kg × 12")
    }
}
