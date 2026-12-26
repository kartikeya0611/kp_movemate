import CryptoKit
import Foundation

/// One thing the inbox holds: a finished workout, or the plan or body document.
public struct SharedItem: Sendable, Equatable {
    /// The workout's id, or the document's name. Muse never sees a workout's id.
    public let id: String
    /// Seconds since 1970; 0 for a document.
    public let startedAt: Int
    public let fingerprint: String
    public let json: String
}

/// The fingerprints of everything that is shared, to compare with what the inbox holds.
public struct ShareChecklist: Sendable, Equatable {
    public struct Entry: Codable, Sendable, Equatable {
        public let id: String
        public let fingerprint: String
    }

    /// Every finished workout, sorted by id.
    public let workouts: [Entry]
    public let planFingerprint: String
    public let bodyFingerprint: String

    /// One fingerprint of all of the above, to tell whether anything changed since the last sync.
    public var overall: String {
        let lines = workouts.map { "\($0.id) \($0.fingerprint)" } + [planFingerprint, bodyFingerprint]
        return ShareFormat.fingerprint(of: lines.joined(separator: "\n"))
    }
}

/// The documents shared beside the workouts.
public enum SharedDocument: String, Sendable, CaseIterable {
    case plan, body
}

/// How shared data is written. The same content must always give the same bytes, because the app finds
/// changes by comparing fingerprints.
enum ShareFormat {
    /// Raise this when the exported format changes, so everything is sent again.
    static let version = 1

    static func json(_ value: some Encodable) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    /// Lowercase hex SHA-256 of the format version and the text.
    static func fingerprint(of text: String) -> String {
        SHA256.hash(data: Data("\(version)\n\(text)".utf8))
            .map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }
            .joined()
    }
}

// The rule for absent values: a value that isn't there (or an empty or blank note) is left out. The
// exception is a measurement Muse should see as missing: a strength set's `weightKg` (null means
// bodyweight) and both values of a body entry are written as null.

/// A finished workout: the history format (`HistoryFile`) with notes, set types and rest added.
struct SharedWorkout: Encodable {
    struct ExerciseNote: Encodable {
        let exercise: String
        let text: String
    }

    struct Row: Encodable {
        let exercise: String
        let setIndex: Int
        /// Only for warm-up and drop sets.
        let setType: SetType?
        let isCardio: Bool
        let weightKg: Double?
        let reps: Int?
        let side: Side?
        let restSeconds: Int?
        let durationMin: Double?
        let speedKmh: Double?
        let inclineLevel: Double?

        private enum CodingKeys: String, CodingKey {
            case exercise, setIndex, setType, weightKg, reps, side, restSeconds, durationMin, speedKmh, inclineLevel
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(exercise, forKey: .exercise)
            try container.encode(setIndex, forKey: .setIndex)
            try container.encodeIfPresent(setType, forKey: .setType)
            if isCardio {
                try container.encodeIfPresent(weightKg, forKey: .weightKg)
            } else {
                try container.encode(weightKg, forKey: .weightKg)
            }
            try container.encodeIfPresent(reps, forKey: .reps)
            try container.encodeIfPresent(side, forKey: .side)
            try container.encodeIfPresent(restSeconds, forKey: .restSeconds)
            try container.encodeIfPresent(durationMin, forKey: .durationMin)
            try container.encodeIfPresent(speedKmh, forKey: .speedKmh)
            try container.encodeIfPresent(inclineLevel, forKey: .inclineLevel)
        }
    }

    let date: String
    let title: String
    let planDay: String?
    let durationMin: Int?
    let source: WorkoutSource
    let notes: String?
    let exerciseNotes: [ExerciseNote]?
    let sets: [Row]
}

/// A body measurement.
struct SharedBodyEntry: Encodable {
    let date: String
    let weightKg: Double
    let waistCm: Double?

    private enum CodingKeys: String, CodingKey {
        case date, weightKg, waistCm
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(date, forKey: .date)
        try container.encode(weightKg, forKey: .weightKg)
        try container.encode(waistCm, forKey: .waistCm)   // nil is written as null
    }
}
