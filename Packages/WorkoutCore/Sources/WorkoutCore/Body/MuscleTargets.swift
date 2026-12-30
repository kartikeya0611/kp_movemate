import Foundation

/// The checked list of what each exercise trains (`data/exercise-muscles.json`), looked up by name.
public struct MuscleTargets: Sendable {
    public static let empty = MuscleTargets(entries: [])

    /// How sure the choice of parts is. Not shown in the app.
    enum Basis: String, Decodable, Sendable {
        case studied, usual, choice
    }

    struct Entry: Decodable, Sendable {
        let exercise: String
        let parts: [BodyPart]
        let words: String
        let basis: Basis
        /// Where a `studied` entry comes from; empty for the others.
        let source: String
    }

    let entries: [Entry]
    private let entriesByKey: [String: Entry]

    public init(data: Data) throws {
        self.init(entries: try JSONDecoder().decode(ListFile.self, from: data).exercises)
    }

    private init(entries: [Entry]) {
        self.entries = entries
        entriesByKey = Dictionary(entries.map { (NameKey.key($0.exercise), $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// The list first, by name, ignoring case and outer spaces; otherwise `MuscleNames`.
    public func target(exercise name: String, muscles: [String]) -> MuscleTarget {
        guard let entry = entriesByKey[NameKey.key(name)] else { return MuscleNames.target(for: muscles) }
        return MuscleTarget(parts: Set(entry.parts), words: entry.words)
    }

    /// No exercise, or a cardio one, lights nothing and says nothing.
    @MainActor
    public func target(for exercise: Exercise?) -> MuscleTarget {
        guard let exercise, exercise.kind != .cardio else { return MuscleTarget(parts: [], words: nil) }
        return target(exercise: exercise.name, muscles: exercise.primaryMuscles)
    }

    private struct ListFile: Decodable {
        let exercises: [Entry]
    }
}
