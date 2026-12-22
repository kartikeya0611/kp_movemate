import Foundation

/// A history file written by Muse: finished workouts to load as past sessions. Unknown fields are ignored.
public struct HistoryFile: Decodable, Sendable {
    public var version: Int
    public var workouts: [HistoryWorkoutDTO]

    /// Decodes a history file, turning any decoding problem into a `PlanImportError`
    /// that names the field at fault (for example `workouts[0].sets[2].reps`).
    public static func decode(from data: Data) throws -> HistoryFile {
        do {
            return try JSONDecoder().decode(HistoryFile.self, from: data)
        } catch let error as DecodingError {
            throw PlanImportError(error)
        } catch {
            throw PlanImportError.invalidFile(field: "(root)", reason: error.localizedDescription)
        }
    }
}

public struct HistoryWorkoutDTO: Decodable, Sendable {
    /// `yyyy-MM-dd`.
    public var date: String
    public var title: String
    public var planDay: String?
    public var durationMin: Int?
    public var source: String
    public var sets: [HistorySetDTO]
}

public struct HistorySetDTO: Decodable, Sendable {
    public var exercise: String
    public var setIndex: Int
    public var weightKg: Double?
    public var reps: Int?
    public var side: Side?
    public var durationMin: Double?
    public var speedKmh: Double?
    public var inclineLevel: Double?
}
