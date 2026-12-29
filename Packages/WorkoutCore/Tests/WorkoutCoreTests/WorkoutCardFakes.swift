import Foundation
@testable import WorkoutCore

/// One step of handing an alert from the notification to the card or back, in a log the fakes share.
enum AlertStep: Equatable {
    case notify, cancel, startPair, start, update, endAll
}

/// Stands in for the Lock Screen and remembers what it was told.
@MainActor
final class FakePresenter: WorkoutCardShowing {
    enum Call: Equatable {
        case start(WorkoutCard, UUID)
        case startPair(CardPair, UUID)
        case update(WorkoutCard)
        case endAll
    }

    struct StartError: Error {}

    var isAllowed = true
    var isAppInForeground = true
    var shown: ShownWorkoutCard?
    var startFails = false
    var startPairFails = false
    /// Hears of every call, after it was carried out.
    var onCall: (AlertStep) -> Void = { _ in }
    private(set) var calls: [Call] = []
    /// How many calls had been made when `waitForChanges` was last called. Nil if it never was.
    private(set) var callCountWhenWaited: Int?

    func start(_ card: WorkoutCard, workoutID: UUID) throws {
        calls.append(.start(card, workoutID))
        if !startFails { shown = ShownWorkoutCard(workoutID: workoutID, card: card) }
        onCall(.start)
        if startFails { throw StartError() }
    }

    func startPair(_ pair: CardPair, workoutID: UUID) throws {
        calls.append(.startPair(pair, workoutID))
        if !startPairFails { shown = ShownWorkoutCard(workoutID: workoutID, card: pair.counting, pair: pair) }
        onCall(.startPair)
        if startPairFails { throw StartError() }
    }

    func update(to card: WorkoutCard) {
        calls.append(.update(card))
        shown = shown.map { ShownWorkoutCard(workoutID: $0.workoutID, card: card) }
        onCall(.update)
    }

    func endAll() {
        calls.append(.endAll)
        shown = nil
        onCall(.endAll)
    }

    func waitForChanges() async { callCountWhenWaited = calls.count }

    func forgetCalls() { calls = [] }
}

/// Stands in for the time until a rest ends: it passes when the test says so.
@MainActor
final class FakeRestEnd {
    private(set) var waits: [Duration] = []
    var lastWait: Duration? { waits.last }
    private var hasArrived = false
    private var waiting: [AsyncStream<Never>.Continuation] = []

    func wait(for duration: Duration) async throws {
        waits.append(duration)
        if !hasArrived {
            let (stream, continuation) = AsyncStream.makeStream(of: Never.self)
            waiting.append(continuation)
            for await _ in stream {}
        }
        try Task.checkCancellation()
    }

    func arrive() {
        hasArrived = true
        for continuation in waiting { continuation.finish() }
        waiting = []
    }
}
