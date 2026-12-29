/// What to light for an exercise, and the words that say the same.
public struct MuscleTarget: Equatable, Sendable {
    public let parts: Set<BodyPart>
    /// Nil when there is nothing to say.
    public let words: String?

    public init(parts: Set<BodyPart>, words: String?) {
        self.parts = parts
        self.words = words
    }
}

/// Reads the muscle names stored with an exercise, for exercises that aren't in the checked list.
public enum MuscleNames {
    /// Known names are lit and unknown ones ignored: a wrong muscle is never lit.
    public static func target(for names: [String]) -> MuscleTarget {
        var parts: Set<BodyPart> = []
        var words: [String] = []
        for name in names {
            guard let known = table[NameKey.key(name)] else { continue }
            parts.formUnion(known.parts)
            if !words.contains(known.words) { words.append(known.words) }
        }
        guard !words.isEmpty else { return MuscleTarget(parts: [], words: nil) }
        // Only the first word keeps its capital: "Lats, glutes".
        let rest = words.dropFirst().map { $0.lowercased() }
        return MuscleTarget(parts: parts, words: ([words[0]] + rest).joined(separator: ", "))
    }

    private struct Known: Sendable {
        let parts: [BodyPart]
        let words: String
    }

    private static let table: [String: Known] = {
        var table: [String: Known] = [:]

        func add(_ names: [String], _ parts: [BodyPart], _ words: String) {
            for name in names {
                table[name] = Known(parts: parts, words: words)
            }
        }

        add(["chest", "pecs", "pectorals"], Muscle.chest.parts, "Chest")
        add(["upper chest"], [.upperChest], "Upper chest")
        add(["lower chest"], [.lowerChest], "Lower chest")

        for shoulder in ["delts", "delt", "deltoid", "deltoids", "shoulder", "shoulders"] {
            add(["front \(shoulder)", "anterior \(shoulder)"], [.frontShoulder], "Front shoulder")
            add(["side \(shoulder)", "lateral \(shoulder)", "middle \(shoulder)", "medial \(shoulder)"],
                [.sideShoulder], "Side shoulder")
            add(["rear \(shoulder)", "posterior \(shoulder)"], [.rearShoulder], "Rear shoulder")
        }
        add(["delts", "delt", "deltoids", "deltoid", "shoulders", "shoulder"],
            [.frontShoulder, .sideShoulder, .rearShoulder], "Shoulders")

        add(["biceps", "bicep"], Muscle.biceps.parts, "Biceps")
        add(["triceps", "tricep"], Muscle.triceps.parts, "Triceps")
        add(["brachioradialis"], [.upperForearm], "Upper forearm")
        add(["forearms", "forearm"], [.upperForearm], "Forearms")

        add(["lats", "lat", "latissimus dorsi"], [.lats], "Lats")
        add(["upper back", "mid back", "middle back", "rhomboids", "middle traps", "mid traps"],
            [.upperBack], "Upper back")
        add(["back"], [.lats, .upperBack], "Back")
        add(["traps", "trapezius", "upper traps"], [.upperTraps], "Upper traps")
        add(["lower back", "erector spinae", "spinal erectors"], [.lowerBack], "Lower back")

        add(["abs", "abdominals", "core"], Muscle.abs.parts, "Abs")
        add(["upper abs"], [.upperAbs], "Upper abs")
        add(["lower abs"], [.lowerAbs], "Lower abs")
        add(["obliques", "side abs"], [.sideAbs], "Side abs")

        add(["quads", "quadriceps"], Muscle.quads.parts, "Quads")
        add(["hamstrings", "hams"], [.hamstrings], "Hamstrings")
        // "Glutes" means main and upper; the side glutes only by name.
        add(["glutes", "gluteus maximus"], [.mainGlutes, .upperGlutes], "Glutes")
        add(["glute medius", "gluteus medius", "abductors", "hip abductors"], [.sideGlutes], "Side glutes")
        add(["adductors", "hip adductors", "inner thighs", "inner thigh"], [.innerThighs], "Inner thighs")

        add(["calves", "calf"], Muscle.calves.parts, "Calves")
        add(["gastrocnemius"], [.upperCalf], "Upper calf")
        add(["soleus"], [.lowerCalf], "Lower calf")

        return table
    }()
}
