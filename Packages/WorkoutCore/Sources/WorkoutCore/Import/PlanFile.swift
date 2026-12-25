import Foundation

/// A plan file written by Muse (spec §5), or by the app for Muse to read. Unknown fields are ignored.
public struct PlanFile: Codable, Sendable {
    public var version: Int
    public var exercises: [ExerciseDTO]
    public var planDays: [PlanDayDTO]

    /// Decodes a plan file, turning any decoding problem into a `PlanImportError`
    /// that names the field at fault (for example `planDays[0].sortOrder`).
    public static func decode(from data: Data) throws -> PlanFile {
        do {
            return try JSONDecoder().decode(PlanFile.self, from: data)
        } catch let error as DecodingError {
            throw PlanImportError(error)
        } catch {
            throw PlanImportError.invalidFile(field: "(root)", reason: error.localizedDescription)
        }
    }
}

public struct ExerciseDTO: Codable, Sendable {
    public var name: String
    public var primaryMuscles: [String]
    public var equipment: String
    public var isUnilateral: Bool
    public var defaultRestSeconds: Int
    public var formCues: [String]
}

public struct PlanDayDTO: Codable, Sendable {
    public var name: String
    public var sortOrder: Int
    public var notes: String?
    public var exercises: [PlanExerciseDTO]
}

public struct PlanExerciseDTO: Codable, Sendable {
    public var exercise: String
    public var targetSets: Int
    public var repRangeLow: Int?
    public var repRangeHigh: Int?
    public var restSeconds: Int
    public var notes: String?
    public var supersetGroup: Int?
}
