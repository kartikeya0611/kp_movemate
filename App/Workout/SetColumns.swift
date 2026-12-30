import CoreGraphics

/// Column widths shared by the set table's header and its rows, so they line up.
enum SetColumns {
    static let set: CGFloat = 40
    static let weight: CGFloat = 64
    static let reps: CGFloat = 56
    static let cardioValue: CGFloat = 50
    static let tick: CGFloat = 44
    static let spacing: CGFloat = 6
    static let rowHeight: CGFloat = 54

    static func width(of field: SetField) -> CGFloat {
        switch field {
        case .weight: weight
        case .reps: reps
        case .minutes, .speed, .incline: cardioValue
        }
    }
}
