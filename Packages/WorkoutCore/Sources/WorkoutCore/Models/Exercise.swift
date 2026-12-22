import Foundation
import SwiftData

/// One exercise in the library, such as "Lat Pulldown". Shared by plan days and logged sets.
@Model
public final class Exercise {
    public var id: UUID = UUID()
    public var name: String
    public var primaryMuscles: [String]
    public var equipment: String
    /// Bundled demo clip name (slice 5); nil until a licensed clip exists.
    public var demoVideoName: String?
    public var formCues: [String]
    public var isUnilateral: Bool
    public var defaultRestSeconds: Int

    /// Cardio when the muscles list says so (for example the treadmill walk), ignoring case and spaces.
    public var kind: ExerciseKind {
        let isCardio = primaryMuscles.contains {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "cardio"
        }
        return isCardio ? .cardio : .strength
    }

    public init(
        name: String,
        primaryMuscles: [String],
        equipment: String,
        demoVideoName: String? = nil,
        formCues: [String],
        isUnilateral: Bool,
        defaultRestSeconds: Int
    ) {
        self.name = name
        self.primaryMuscles = primaryMuscles
        self.equipment = equipment
        self.demoVideoName = demoVideoName
        self.formCues = formCues
        self.isUnilateral = isUnilateral
        self.defaultRestSeconds = defaultRestSeconds
    }
}
