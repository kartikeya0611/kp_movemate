import CoreGraphics

/// Column widths shared by the set table's header and its rows, so they line up.
enum SetColumns {
    static let set: CGFloat = 40
    static let weight: CGFloat = 60
    static let reps: CGFloat = 48
    static let cardioValue: CGFloat = 50
    static let tick: CGFloat = 36
    static let spacing: CGFloat = 6

    static func width(of field: SetField) -> CGFloat {
        switch field {
        case .weight: weight
        case .reps: reps
        case .minutes, .speed, .incline: cardioValue
        }
    }
}
