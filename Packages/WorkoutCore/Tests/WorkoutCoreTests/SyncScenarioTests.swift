import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

/// The phone's and the Watch's real logic, joined by a connection that can misbehave.
@MainActor
final class SyncScenarioTests {
    private let t0 = Date(timeIntervalSince1970: 1_700_000_000)
    private let ctx: ModelContext
    private let rest = FakeRest()
    private let alerts = FakeAlerts()
    /// Ten unticked sets of one exercise, 70 kg × 10 with 90 s of rest.
    private let sets: [WorkoutSet]
    private let phone: PhoneSync
    private let link: FakeLink
    private let watch: WatchStore
    private let fileURL = FileManager.default.temporaryDirectory.appending(path: "Sync-\(UUID().uuidString).json")

    init() throws {
        ctx = try makeContext()
        let exercise = Exercise(
            name: "Lat Pulldown", primaryMuscles: [], equipment: "cable",
            formCues: [], isUnilateral: false, defaultRestSeconds: 90
        )
        ctx.insert(exercise)
        let workout = logWorkout(
            ctx, exercise: exercise, startedAt: t0,
            sets: (0..<10).map { ($0, nil, .normal, 70, 10) }, finished: false
        )
        for set in workout.sets { set.completedAt = nil }
        try ctx.save()
        sets = workout.sortedExercises[0].sortedSets

        phone = PhoneSync(context: ctx, rest: rest, defaults: InMemoryDefaults())
        link = FakeLink(phone: phone, now: t0)
        watch = WatchStore(fileURL: fileURL, sender: link, alerts: alerts)
        link.watch = watch
        try link.phoneChanged()
    }

    deinit {
        try? FileManager.default.removeItem(at: fileURL)
    }

    // MARK: - Helpers

    /// Moves the clock to `t0` plus some seconds.
    private func advance(to seconds: TimeInterval) -> Date {
        link.now = at(seconds)
        return link.now
    }

    private func at(_ seconds: TimeInterval) -> Date { t0.addingTimeInterval(seconds) }

    private func setReachable(_ isReachable: Bool, at seconds: TimeInterval) {
        let now = advance(to: seconds)
        link.isPhoneReachable = isReachable
        watch.phoneReachabilityChanged(now: now)
    }

    /// Ticks a set on the phone and starts its rest, as the app does.
    private func tickOnPhone(_ index: Int, at seconds: TimeInterval) throws {
        let now = advance(to: seconds)
        try WorkoutSession.tick(sets[index], at: now, in: ctx)
        rest.timer = RestTimer(setID: sets[index].id, startedAt: now, seconds: 90, nextLabel: "Set 3 · Lat Pulldown")
        try link.phoneChanged()
    }

    /// Both devices hold the same workout and rest, and nothing waits to be sent.
    private func expectInStep(sourceLocation: SourceLocation = #_sourceLocation) throws {
        let onPhone = try phone.currentSnapshot(now: link.now)
        let onWatch = try #require(watch.shown(at: link.now), sourceLocation: sourceLocation)
        #expect(onWatch.workout == onPhone.workout, sourceLocation: sourceLocation)
        #expect(onWatch.rest == onPhone.rest, sourceLocation: sourceLocation)
        #expect(watch.unsent.isEmpty, sourceLocation: sourceLocation)
        #expect(watch.isOffline(at: link.now) == false, sourceLocation: sourceLocation)
    }

    // MARK: - Scenarios

    @Test func tenTicksOfflineThenReconnect() throws {
        setReachable(false, at: 1)
        for index in 0..<10 {
            watch.tickCurrentSet(now: advance(to: Double(100 * (index + 1))))
        }
        #expect(sets.allSatisfy { $0.completedAt == nil })
        #expect(watch.unsent.count == 10)

        setReachable(true, at: 1010)
        #expect(sets.map(\.completedAt) == (1...10).map { at(Double(100 * $0)) })
        #expect(rest.timer?.endsAt == at(1090))
        try expectInStep()
    }

    @Test func lostAnswersAreRetriedOnce() throws {
        link.toWatch.fault = .drop
        watch.tickCurrentSet(now: advance(to: 10))
        #expect(sets[0].completedAt == at(10))
        #expect(watch.unsent.count == 1)

        link.toWatch.fault = nil
        _ = advance(to: 20)
        watch.resend()
        #expect(sets[0].completedAt == at(10))
        #expect(sets.count { $0.completedAt != nil } == 1)
        #expect(rest.replaceCount == 1)
        try expectInStep()
        #expect(alerts.calls == [.schedule(at(100), "next: Set 2 · Lat Pulldown")])
    }

    @Test func lostCommandIsSentAgain() throws {
        link.toPhone.fault = .drop
        watch.tickCurrentSet(now: advance(to: 10))
        #expect(sets[0].completedAt == nil)
        link.toPhone.fault = nil
        _ = advance(to: 20)
        watch.resend()
        #expect(sets[0].completedAt == at(10))
        try expectInStep()
    }

    @Test func bothDevicesTickDifferentSetsOffline() throws {
        setReachable(false, at: 1)
        watch.tickCurrentSet(now: advance(to: 10))
        try tickOnPhone(1, at: 20)
        #expect(sets[0].completedAt == nil)
        #expect(alerts.calls == [.schedule(at(100), "next: Set 2 · Lat Pulldown")])

        setReachable(true, at: 30)
        #expect(sets[0].completedAt == at(10))
        #expect(sets[1].completedAt == at(20))
        // The newer tick's rest wins, and it is the phone's to announce.
        #expect(rest.timer?.setID == sets[1].id)
        #expect(rest.timer?.owner == .phone)
        #expect(alerts.calls.last == .cancel)
        try expectInStep()
    }

    @Test(arguments: [true, false])
    func delayedMessagesArriveInAnyOrder(isReversed: Bool) throws {
        link.toPhone.fault = .delay
        link.toWatch.fault = .delay
        watch.tickCurrentSet(now: advance(to: 10))
        watch.changeRest(by: 15, now: advance(to: 20))
        watch.flushEdits(now: advance(to: 21))
        watch.skipRest(now: advance(to: 30))
        watch.tickCurrentSet(now: advance(to: 40))

        _ = advance(to: 50)
        link.toPhone.deliverDelayed(isReversed: isReversed)
        link.toWatch.deliverDelayed(isReversed: isReversed)
        #expect(sets.prefix(3).map(\.completedAt) == [at(10), at(40), nil])
        #expect(rest.timer?.endsAt == at(130))
        try expectInStep()
    }

    @Test func timeAddedJustBeforeTheEndSurvivesALostAnswer() throws {
        watch.tickCurrentSet(now: advance(to: 5))
        watch.changeRest(by: 15, now: advance(to: 94.5))

        // The phone's own rest runs out, and an edit there sends a snapshot without one.
        let now = advance(to: 95.2)
        rest.timer = nil
        sets[5].weightKg = 80
        try ctx.save()
        try link.phoneChanged()
        #expect(watch.shown(at: now)?.rest?.endsAt == at(110))

        link.toWatch.fault = .drop
        watch.flushEdits(now: advance(to: 95.5))
        #expect(watch.unsent.count == 1)
        #expect(alerts.calls.last == .schedule(at(110), "next: Set 2 · Lat Pulldown"))

        link.toWatch.fault = nil
        _ = advance(to: 97)
        watch.resend()
        #expect(rest.timer?.endsAt == at(110))
        #expect(alerts.calls.count == 2, "the buzz stays at the new end")
        try expectInStep()
    }

    @Test func duplicatedMessagesCountOnce() throws {
        link.toPhone.fault = .duplicate
        link.toWatch.fault = .duplicate
        watch.turnCurrentSet(.weight, steps: 1, now: advance(to: 5))
        watch.tickCurrentSet(now: advance(to: 10))
        #expect(sets.count { $0.completedAt != nil } == 1)
        #expect(sets[0].weightKg == 70.5)
        #expect(rest.replaceCount == 1)
        #expect(alerts.calls.count == 1)
        try expectInStep()
    }
}

/// The connection between the two. Messages travel as JSON, at the time `now`.
@MainActor
private final class FakeLink: CommandSending {
    enum Fault {
        case drop, delay, duplicate
    }

    /// One direction of the connection.
    @MainActor
    final class Direction {
        /// What happens to messages sent from now on; nil delivers them normally.
        var fault: Fault?
        var receive: @MainActor (Data) -> Void = { _ in }
        private var delayed: [Data] = []

        func send(_ message: Data) {
            switch fault {
            case nil: receive(message)
            case .drop: break
            case .delay: delayed.append(message)
            case .duplicate:
                receive(message)
                receive(message)
            }
        }

        /// Delivers what was delayed, and everything after it normally.
        func deliverDelayed(isReversed: Bool) {
            fault = nil
            let messages = isReversed ? delayed.reversed() : delayed
            delayed = []
            messages.forEach(receive)
        }
    }

    var isPhoneReachable = true
    var now: Date
    weak var watch: WatchStore?
    let toPhone = Direction()
    let toWatch = Direction()
    private let phone: PhoneSync

    init(phone: PhoneSync, now: Date) {
        self.phone = phone
        self.now = now
        toPhone.receive = { [weak self] in self?.phoneReceives($0) }
        toWatch.receive = { [weak self] in self?.watchReceives($0) }
    }

    func send(_ commands: [WatchCommand]) {
        guard isPhoneReachable else { return }
        do {
            toPhone.send(try JSONEncoder().encode(commands))
        } catch {
            Issue.record(error)
        }
    }

    /// Call after a change on the phone, like the app does after every save.
    func phoneChanged() throws {
        guard let snapshot = try phone.storeChanged(now: now), isPhoneReachable else { return }
        toWatch.send(try JSONEncoder().encode(snapshot))
    }

    private func phoneReceives(_ message: Data) {
        do {
            let commands = try JSONDecoder().decode([WatchCommand].self, from: message)
            toWatch.send(try JSONEncoder().encode(try phone.receive(commands, now: now)))
        } catch {
            Issue.record(error)
        }
    }

    private func watchReceives(_ message: Data) {
        do {
            watch?.receive(try JSONDecoder().decode(WorkoutSnapshot.self, from: message), now: now)
        } catch {
            Issue.record(error)
        }
    }
}
