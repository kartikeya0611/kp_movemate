import SwiftUI

/// One day in the week strip: weekday letter above the date number.
struct WeekDayView: View {
    let date: Date
    let isToday: Bool

    var body: some View {
        VStack(spacing: 6) {
            Text(date, format: .dateTime.weekday(.narrow))
                .font(.caption.bold())
            Text(date, format: .dateTime.day())
                .font(.caption)
                .foregroundStyle(isToday ? Theme.lime : .primary)
                .frame(width: 28, height: 28)
                .overlay {
                    if isToday {
                        Circle().strokeBorder(Theme.lime, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                    }
                }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isToday ? .isSelected : [])
    }
}
