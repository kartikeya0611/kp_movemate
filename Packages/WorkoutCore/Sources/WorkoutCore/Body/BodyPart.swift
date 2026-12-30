/// The two pictures of the body.
public enum BodySide: String, Sendable, CaseIterable {
    case front, back
}

/// A muscle as the app names it in the muscle map's list, the finish animation and VoiceOver.
public enum Muscle: String, CaseIterable, Sendable {
    case chest, frontShoulder, sideShoulder, rearShoulder, biceps, triceps, forearms, lats, upperBack,
         upperTraps, lowerBack, abs, sideAbs, quads, hamstrings, glutes, innerThighs, calves

    public var name: String {
        switch self {
        case .chest: "Chest"
        case .frontShoulder: "Front shoulder"
        case .sideShoulder: "Side shoulder"
        case .rearShoulder: "Rear shoulder"
        case .biceps: "Biceps"
        case .triceps: "Triceps"
        case .forearms: "Forearms"
        case .lats: "Lats"
        case .upperBack: "Upper back"
        case .upperTraps: "Upper traps"
        case .lowerBack: "Lower back"
        case .abs: "Abs"
        case .sideAbs: "Side abs"
        case .quads: "Quads"
        case .hamstrings: "Hamstrings"
        case .glutes: "Glutes"
        case .innerThighs: "Inner thighs"
        case .calves: "Calves"
        }
    }

    public var parts: [BodyPart] {
        BodyPart.allCases.filter { $0.muscle == self }
    }

    /// The muscles of `parts` for the middle of a sentence, in the order of `allCases`: "chest, side shoulder".
    public static func words(for parts: Set<BodyPart>) -> String {
        let muscles = Set(parts.map(\.muscle))
        return allCases.filter(muscles.contains).map { $0.name.lowercased() }.joined(separator: ", ")
    }
}

/// A piece of a muscle that can be lit on its own. The raw values are used in the data files.
public enum BodyPart: String, CaseIterable, Codable, Sendable {
    case upperChest, lowerChest, frontShoulder, sideShoulder, rearShoulder, bicepsLong, bicepsShort, upperForearm,
         tricepsLong, tricepsRest, lats, upperBack, upperTraps, lowerBack, upperAbs, lowerAbs, sideAbs,
         outerQuad, innerQuad, middleQuad, hamstrings, mainGlutes, upperGlutes, sideGlutes, innerThighs,
         upperCalf, lowerCalf

    public var muscle: Muscle {
        switch self {
        case .upperChest, .lowerChest: .chest
        case .frontShoulder: .frontShoulder
        case .sideShoulder: .sideShoulder
        case .rearShoulder: .rearShoulder
        case .bicepsLong, .bicepsShort: .biceps
        case .upperForearm: .forearms
        case .tricepsLong, .tricepsRest: .triceps
        case .lats: .lats
        case .upperBack: .upperBack
        case .upperTraps: .upperTraps
        case .lowerBack: .lowerBack
        case .upperAbs, .lowerAbs: .abs
        case .sideAbs: .sideAbs
        case .outerQuad, .innerQuad, .middleQuad: .quads
        case .hamstrings: .hamstrings
        case .mainGlutes, .upperGlutes, .sideGlutes: .glutes
        case .innerThighs: .innerThighs
        case .upperCalf, .lowerCalf: .calves
        }
    }

    /// What tells it from the muscle's other parts, for after the muscle's name: "upper", "long head".
    /// A muscle with one part gives its own name.
    public var shortName: String {
        switch self {
        case .upperChest, .upperAbs, .upperGlutes, .upperCalf: "upper"
        case .lowerChest, .lowerAbs, .lowerCalf: "lower"
        case .bicepsLong, .tricepsLong: "long head"
        case .bicepsShort: "short head"
        case .tricepsRest: "the rest"
        case .outerQuad: "outer"
        case .innerQuad: "inner"
        case .middleQuad: "middle"
        case .mainGlutes: "main"
        case .sideGlutes: "side"
        case .frontShoulder, .sideShoulder, .rearShoulder, .upperForearm, .lats, .upperBack, .upperTraps,
             .lowerBack, .sideAbs, .hamstrings, .innerThighs:
            muscle.name.lowercased()
        }
    }

    /// The side a small drawing shows it on.
    public var mainSide: BodySide {
        switch self {
        case .rearShoulder, .tricepsLong, .tricepsRest, .lats, .upperBack, .upperTraps, .lowerBack,
             .hamstrings, .mainGlutes, .upperGlutes, .sideGlutes, .upperCalf, .lowerCalf:
            .back
        case .upperChest, .lowerChest, .frontShoulder, .sideShoulder, .bicepsLong, .bicepsShort, .upperForearm,
             .upperAbs, .lowerAbs, .sideAbs, .outerQuad, .innerQuad, .middleQuad, .innerThighs:
            .front
        }
    }
}
