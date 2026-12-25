import Foundation
import Testing
@testable import WorkoutCore

struct TransferredCommandsTests {
    private let commands = (0..<3).map { index in
        WatchCommand(
            id: UUID(), workoutID: UUID(), madeAt: Date(timeIntervalSince1970: 1_700_000_000 + Double(index)),
            action: .skipRest(setID: UUID())
        )
    }

    @Test func eachCommandIsTakenOnce() {
        var transferred = TransferredCommands()
        #expect(transferred.takeNew(from: Array(commands[0...1]), stillWaiting: []) == Array(commands[0...1]))
        #expect(transferred.takeNew(from: commands, stillWaiting: []) == [commands[2]])
        #expect(transferred.takeNew(from: commands, stillWaiting: []).isEmpty)
    }

    @Test func rememberedAcrossARelaunch() {
        var transferred = TransferredCommands()
        _ = transferred.takeNew(from: commands, stillWaiting: [])
        var reopened = TransferredCommands(ids: transferred.ids)
        #expect(reopened.takeNew(from: commands, stillWaiting: []).isEmpty)
    }

    /// The app was closed after handing a command over but before noting it.
    @Test func oneStillWaitingIsNotTakenAgain() {
        var transferred = TransferredCommands()
        #expect(transferred.takeNew(from: commands, stillWaiting: [commands[0].id]) == Array(commands[1...2]))
        // Delivered since, but not confirmed yet.
        #expect(transferred.takeNew(from: commands, stillWaiting: []).isEmpty)
    }

    @Test func aFailedOneIsTakenAgain() {
        var transferred = TransferredCommands()
        _ = transferred.takeNew(from: commands, stillWaiting: [])
        transferred.transferFailed([commands[1]])
        #expect(transferred.takeNew(from: commands, stillWaiting: []) == [commands[1]])
    }

    @Test func confirmedOnesAreForgotten() {
        var transferred = TransferredCommands()
        _ = transferred.takeNew(from: commands, stillWaiting: [])
        _ = transferred.takeNew(from: [commands[2]], stillWaiting: [])
        #expect(transferred.ids == [commands[2].id])
    }
}
