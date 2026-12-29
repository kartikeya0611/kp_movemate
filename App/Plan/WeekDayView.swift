import SwiftUI

/// One day in the week strip: weekday letter above the date number.
struct WeekDayView: View {
    let date: Date
    let isToday: Bool
    /// A workout was finished on this day.
    let hasWorkout: Bool

    var body: some View {
        VStack(spacing: 6) {
            Text(date, format: .dateTime.weekday(.narrow))
                .font(.caption.bold())
            Image(systemName: hasWorkout ? "checkmark.circle.fill" : "circle")
                .font(.caption)
                .foregroundStyle(hasWorkout ? Theme.accent : Color.white.opacity(0.25))
            Text(date, format: .dateTime.day())
                .font(.caption)
                .foregroundStyle(isToday ? Theme.accent : .primary)
                .frame(width: 28, height: 28)
                .overlay {
                    if isToday {
                        Circle().strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                    }
                }
        }
        // Seven columns share the screen width, so they stop growing before the accessibility sizes.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isToday ? .isSelected : [])
        .accessibilityValue(hasWorkout ? "Workout done" : "")
    }
}
