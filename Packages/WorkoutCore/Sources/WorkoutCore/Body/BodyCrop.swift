import CoreGraphics

/// Which area of the body a small drawing shows.
public enum BodyCrop: Hashable, Sendable {
    case whole, torso, core, legs

    public var rect: CGRect {
        switch self {
        case .whole: CGRect(origin: .zero, size: BodyDrawing.size)
        case .torso: CGRect(x: 200, y: 190, width: 624, height: 570)
        case .core: CGRect(x: 260, y: 300, width: 504, height: 460)
        case .legs: CGRect(x: 290, y: 620, width: 444, height: 740)
        }
    }

    /// The closest area that still shows all of `parts`.
    public static func best(for parts: Set<BodyPart>) -> BodyCrop {
        let core: Set<BodyPart> = [.upperAbs, .lowerAbs, .sideAbs]
        let legs: Set<BodyPart> = [
            .outerQuad, .innerQuad, .middleQuad, .hamstrings, .mainGlutes, .upperGlutes, .sideGlutes, .innerThighs,
            .upperCalf, .lowerCalf,
        ]
        if parts.isEmpty { return .whole }
        if parts.isSubset(of: core) { return .core }
        if parts.isSubset(of: legs) { return .legs }
        if parts.isDisjoint(with: legs) { return .torso }
        return .whole
    }

    /// The side most muscles of `parts` are shown on. A tie is the front.
    ///
    /// Muscles are counted, not parts: some are split into two or three, which says nothing about their weight.
    /// Forearms are left out, because they are small and only ever help with what a day is about. On their own they
    /// are shown on their own side.
    public static func side(for parts: Set<BodyPart>) -> BodySide {
        let muscles = Set(parts.map(\.muscle))
        let counted = muscles == [.forearms] ? muscles : muscles.subtracting([.forearms])
        let back = counted.filter { $0.parts.first?.mainSide == .back }.count
        return back > counted.count - back ? .back : .front
    }
}
