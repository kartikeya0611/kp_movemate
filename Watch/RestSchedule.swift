import SwiftUI
import WorkoutCore

/// Tells the rest screen's `TimelineView` when to redraw. A new end time makes it start again from now.
struct RestSchedule: TimelineSchedule {
    let endsAt: Date

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> [Date] {
        // The system asks for the low frequency while the wrist is down.
        RestDisplay.updateDates(from: startDate, endsAt: endsAt, lowFrequency: mode == .lowFrequency)
    }
}
