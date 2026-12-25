import Foundation
import OSLog

extension WatchStore {
    nonisolated static let logger = Logger(
        subsystem: "io.github.kartikeya0611.workout", category: "watch"
    )

    /// What the Watch keeps between launches.
    struct SavedState: Codable {
        /// The last one from the phone, or nil before the first.
        var snapshot: WorkoutSnapshot?
        /// Handed to the sender, but not confirmed by a snapshot yet.
        var queue: [WatchCommand] = []
        /// Changes still being made with the Crown or the rest buttons; shown, but not sent yet.
        var drafts: [WatchCommand] = []
        /// When the scheduled "Rest over" alert sounds. Saved because the alert outlives the app.
        var alertTime: Date?
        /// The set whose rest was moved here in a message that didn't reach the phone, until the phone confirms it.
        var lostTimeChangeSetID: UUID?

        mutating func queueDrafts() {
            for command in drafts {
                queue.add(command)
            }
            drafts = []
        }

        /// The state saved in `url`; empty if there is none or it can't be read.
        static func load(from url: URL) -> SavedState {
            do {
                return try JSONDecoder().decode(SavedState.self, from: Data(contentsOf: url))
            } catch CocoaError.fileReadNoSuchFile {
                return SavedState()
            } catch {
                logger.error("Reading the Watch state failed: \(String(describing: error), privacy: .public)")
                return SavedState()
            }
        }

        /// A failure is only logged: the state in memory stays, and the next change saves again.
        func save(to url: URL) {
            do {
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(), withIntermediateDirectories: true
                )
                try JSONEncoder().encode(self).write(to: url, options: .atomic)
            } catch {
                logger.error("Saving the Watch state failed: \(String(describing: error), privacy: .public)")
            }
        }
    }
}

extension WatchCommand.Action {
    func isEdit(of setID: UUID) -> Bool {
        if case .edit(setID, _) = self { true } else { false }
    }

    func isTimeChange(of setID: UUID) -> Bool {
        if case .setRestEnd(setID, _) = self { true } else { false }
    }

    /// Whether this makes `other`, made earlier, pointless: new numbers for the same set,
    /// or a new end for the same rest.
    func replaces(_ other: WatchCommand.Action) -> Bool {
        switch self {
        case let .edit(setID, _): other.isEdit(of: setID)
        case let .setRestEnd(setID, _): other.isTimeChange(of: setID)
        case .tick, .skipRest: false
        }
    }
}

extension [WatchCommand] {
    /// Adds a command at the end, in place of any it replaces.
    mutating func add(_ command: WatchCommand) {
        removeAll { command.action.replaces($0.action) }
        append(command)
    }
}
