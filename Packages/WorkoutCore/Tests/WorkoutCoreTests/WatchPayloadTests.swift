import Foundation
import Testing
@testable import WorkoutCore

struct WatchPayloadTests {
    private let t0 = Date(timeIntervalSince1970: 1_700_000_000.123)

    @Test func snapshotRoundTrip() throws {
        let row = WorkoutSnapshot.Row(
            id: UUID(), number: 1, setCount: 3, setIndex: 0, rowOrder: 0, type: .normal, side: .left,
            values: SetValues(weightKg: 42.5, reps: 9), completedAt: t0, restAfterTick: 90, tickChangedAt: t0
        )
        let slot = WorkoutSnapshot.Slot(
            id: UUID(), exerciseID: UUID(), name: "A", kind: .strength, sortOrder: 0, targetSets: 3,
            repRangeLow: 8, repRangeHigh: 12, restSeconds: 90, notes: "", rows: [row]
        )
        let snapshot = WorkoutSnapshot(
            revision: 7,
            workout: .init(id: UUID(), title: "Test", planDayID: nil, startedAt: t0, exercises: [slot]),
            rest: RestTimer(setID: row.id, startedAt: t0, seconds: 90, nextLabel: "Set 2 · A", owner: .watch),
            appliedCommandIDs: [UUID()]
        )

        let payload = try WatchPayload.encode(snapshot)

        #expect(payload["payload"] is Data)
        #expect(WatchPayload.snapshot(from: payload) == snapshot)
    }

    @Test func commandsRoundTrip() throws {
        let setID = UUID()
        let actions: [WatchCommand.Action] = [
            .tick(setID: setID, values: SetValues(weightKg: 42.5, reps: 9), valuesChangedAt: t0),
            .edit(setID: setID, values: SetValues(reps: 10)),
            .setRestEnd(setID: setID, endsAt: t0.addingTimeInterval(105)),
            .skipRest(setID: setID),
        ]
        let commands = actions.map { WatchCommand(id: UUID(), workoutID: UUID(), madeAt: t0, action: $0) }

        let payload = try WatchPayload.encode(commands)

        #expect(payload["payload"] is Data)
        #expect(WatchPayload.commands(from: payload) == commands)
    }

    @Test func junkGivesNil() {
        let missingKey: [String: Any] = ["other": Data()]
        let wrongType: [String: Any] = ["payload": "text"]
        let brokenJSON: [String: Any] = ["payload": Data("{".utf8)]
        for junk in [[:], missingKey, wrongType, brokenJSON] {
            #expect(WatchPayload.snapshot(from: junk) == nil)
            #expect(WatchPayload.commands(from: junk) == nil)
        }
    }
}
