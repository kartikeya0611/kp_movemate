import SwiftUI
import WorkoutCore

/// The three oranges for how many sets a part got in a week, on Plan's body and on the muscle map.
enum SetShade {
    /// 1 to 4 sets, 5 to 7, and 8 or more: `MuscleSets.step` 1, 2 and 3.
    static let all = [
        Color(red: 0xA3 / 255, green: 0x4A / 255, blue: 0x2C / 255),
        Color(red: 0xD2 / 255, green: 0x5A / 255, blue: 0x33 / 255),
        Color(red: 0xFF / 255, green: 0x7E / 255, blue: 0x4F / 255),
    ]

    /// Nil for step 0, no sets.
    static func colour(step: Int) -> Color? {
        step > 0 ? all[min(step, all.count) - 1] : nil
    }
}
