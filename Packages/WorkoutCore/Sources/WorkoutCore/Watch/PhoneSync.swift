import Foundation
import OSLog
import SwiftData

/// Whatever holds the phone's running rest (`RestController` in the app, a fake in tests).
@MainActor
public protocol RestHolding: AnyObject {
    var timer: RestTimer? { get }
    /// Swaps the running rest for another, or ends it with nil, along with its notification.
    func replace(with timer: RestTimer?)
}

/// The phone's side of the Watch link, without the connection itself: turns the store into snapshots for the
/// Watch and applies the commands that come back (in `PhoneSync+Apply.swift`).
///
/// It remembers when each set last changed, so an older Watch change never undoes a newer one from the phone.
/// Phone changes are found by comparing the workout with how it was last time, so the views need no extra code.
@MainActor
public final class PhoneSync {
    static let storageKey = "phoneSync"
    static let logger = Logger(subsystem: "io.github.kartikeya0611.workout", category: "watch")

    let context: ModelContext
    let rest: any RestHolding
    private let defaults: UserDefaults
    private(set) var record: Record
    /// True while `receive` runs. Its own changes call `storeChanged` back, and those are not phone edits.
    var isReceiving = false

    public init(context: ModelContext, rest: any RestHolding, defaults: UserDefaults) {
        self.context = context
        self.rest = rest
        self.defaults = defaults
        self.record = Self.loadRecord(from: defaults)
    }

    /// Call after every save and every rest change. Returns the snapshot to send,
    /// or nil when nothing the Watch sees has changed.
    public func storeChanged(now: Date) throws -> WorkoutSnapshot? {
        guard !isReceiving else { return nil }
        let info = try activeInfo()
        // Compared as the Watch sees them now: it notices by itself that a rest has run out.
        let isSameRest = ChangeRules.running(rest.timer, at: now) == ChangeRules.running(record.rest, at: now)
        let wasSentBefore = record.revision > 0
        if wasSentBefore, isSameRest, info == record.info { return nil }
        return try makeSnapshot(of: info, now: now)
    }

    /// The workout and rest as they are now, whether or not they changed.
    public func currentSnapshot(now: Date) throws -> WorkoutSnapshot {
        try makeSnapshot(of: activeInfo(), now: now)
    }

    // MARK: - Helpers

    private func activeInfo() throws -> WorkoutSnapshot.Info? {
        try WorkoutSession.unfinished(in: context).map(SnapshotBuilder.info)
    }

    private func makeSnapshot(of info: WorkoutSnapshot.Info?, now: Date) throws -> WorkoutSnapshot {
        var updated = try updatedRecord(active: info, now: now)
        updated.rest = latestRest(now: now)
        updated.advanceRevision(now: now)
        store(updated, encoded: try JSONEncoder().encode(updated))
        return updated.snapshot(now: now)
    }

    /// `record` brought up to date with the store, where `active` is the workout in progress.
    /// When the last one seen isn't any more, it was finished or discarded, and it joins the closed workouts.
    /// Another workout may already have taken its place.
    func updatedRecord(active: WorkoutSnapshot.Info?, now: Date) throws -> Record {
        var updated = record
        if let last = record.infoWithChangeTimes, last.id != active?.id {
            let stored = try ClosedWorkout.storedWorkout(last.id, in: context)
            updated.addClosedWorkout(last, stored: stored, now: now)
        }
        updated.removeExpiredClosedWorkouts(now: now)
        // A tick may have brought back a discarded workout just before the app was killed, too early to be recorded.
        // Noted here, so that deleting it from History is final.
        for index in updated.closedWorkouts.indices where updated.closedWorkouts[index].ending == .discardedEmpty {
            if try ClosedWorkout.storedWorkout(updated.closedWorkouts[index].info.id, in: context) != nil {
                updated.closedWorkouts[index].ending = .finished
            }
        }
        updated.notePhoneChanges(in: active, now: now)
        return updated
    }

    /// The phone's rest, or the last one seen if that has run out since: a "+15" made on the Watch in time
    /// may still arrive.
    func latestRest(now: Date) -> RestTimer? {
        ChangeRules.latestRest(current: rest.timer, lastKnown: record.rest, now: now)
    }

    /// Keeps `record` for the next call and, as `encoded`, for the next launch.
    func store(_ record: Record, encoded: Data) {
        self.record = record
        defaults.set(encoded, forKey: Self.storageKey)
    }

    /// The whole store was replaced by a backup: no workout or rest seen before counts any more, and no late tick may
    /// bring one back. The revision stays, so the Watch takes the next snapshot for newer than the ones it has, and so
    /// do the commands already dealt with.
    public func forgetWorkouts() {
        record.forgetWorkouts()
        Self.forgetWorkouts(in: defaults)
    }

    /// The same for the stored record only, for when no `PhoneSync` exists yet.
    static func forgetWorkouts(in defaults: UserDefaults) {
        guard defaults.data(forKey: storageKey) != nil else { return }
        var record = loadRecord(from: defaults)
        record.forgetWorkouts()
        if let encoded = try? JSONEncoder().encode(record) {
            defaults.set(encoded, forKey: storageKey)
        } else {
            defaults.removeObject(forKey: storageKey)
        }
    }

    private static func loadRecord(from defaults: UserDefaults) -> Record {
        guard let data = defaults.data(forKey: storageKey) else { return Record() }
        do {
            return try JSONDecoder().decode(Record.self, from: data)
        } catch {
            logger.error("Reading the Watch record failed: \(String(describing: error), privacy: .public)")
            return Record()
        }
    }
}

extension PhoneSync {
    /// When a set's numbers and its tick last changed, on either device. Nil if not since the workout started.
    struct SetChanges: Codable {
        var valuesChangedAt: Date?
        var tickChangedAt: Date?
    }

    /// What the phone remembers between calls and launches.
    struct Record: Codable {
        static let maxCommandIDs = 200

        /// The active workout as last seen, without change times. Nil when there was none.
        var info: WorkoutSnapshot.Info?
        /// The rest as last seen. It may be over by now; see `latestRest`.
        var rest: RestTimer?
        /// By set id.
        var changes: [UUID: SetChanges] = [:]
        /// The workouts closed most recently, oldest first. Late Watch ticks can still be added to these.
        var closedWorkouts: [ClosedWorkout] = []
        /// 0 until the first snapshot.
        var revision = 0
        /// Oldest first.
        var appliedCommandIDs: [UUID] = []

        /// Compares the workout with how it was last seen and records `now` for every set that differs.
        /// A different workout starts with no change times.
        mutating func notePhoneChanges(in newInfo: WorkoutSnapshot.Info?, now: Date) {
            if let newInfo, newInfo.id == info?.id {
                let oldRows = Dictionary(uniqueKeysWithValues: (info?.rows ?? []).map { ($0.id, $0) })
                for row in newInfo.rows {
                    guard let oldRow = oldRows[row.id] else { continue }
                    if row.values != oldRow.values {
                        changes[row.id, default: SetChanges()].valuesChangedAt = now
                    }
                    if row.completedAt != oldRow.completedAt {
                        changes[row.id, default: SetChanges()].tickChangedAt = now
                    }
                }
            } else if newInfo != nil {
                changes = [:]
            }
            info = newInfo
        }

        /// Remembers that a command was dealt with, so the Watch stops sending it.
        mutating func addAppliedCommand(_ id: UUID) {
            appliedCommandIDs = Array((appliedCommandIDs + [id]).suffix(Self.maxCommandIDs))
        }

        mutating func forgetWorkouts() {
            info = nil
            rest = nil
            changes = [:]
            closedWorkouts = []
        }

        /// Based on the clock, so a reinstalled phone app still counts on from its old snapshots.
        mutating func advanceRevision(now: Date) {
            revision = max(revision + 1, Int(now.timeIntervalSince1970 * 1000))
        }

        /// The active workout as last seen, with each set's change times filled in.
        var infoWithChangeTimes: WorkoutSnapshot.Info? {
            var workout = info
            if let info {
                workout?.exercises = info.exercises.map(addingChangeTimes)
            }
            return workout
        }

        /// The snapshot to send: the workout with its change times, and the rest if still running.
        func snapshot(now: Date) -> WorkoutSnapshot {
            WorkoutSnapshot(
                revision: revision, workout: infoWithChangeTimes, rest: ChangeRules.running(rest, at: now),
                appliedCommandIDs: appliedCommandIDs
            )
        }

        private func addingChangeTimes(to slot: WorkoutSnapshot.Slot) -> WorkoutSnapshot.Slot {
            var slot = slot
            for index in slot.rows.indices {
                let change = changes[slot.rows[index].id]
                slot.rows[index].valuesChangedAt = change?.valuesChangedAt
                slot.rows[index].tickChangedAt = change?.tickChangedAt
            }
            return slot
        }
    }
}

private extension WorkoutSnapshot.Info {
    /// Every set row of every exercise.
    var rows: [WorkoutSnapshot.Row] { exercises.flatMap(\.rows) }
}
