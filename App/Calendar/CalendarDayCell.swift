import SwiftUI

/// One day of the month. With a workout it is filled orange, says what was done and can be tapped.
struct CalendarDayCell: View {
    let date: Date
    /// The titles of the day's workouts, in order of start.
    let titles: [String]
    let isToday: Bool
    let isFuture: Bool
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Group {
            if titles.isEmpty {
                CalendarDayMark(date: date, titles: titles, isToday: isToday, isFuture: isFuture, isSelected: false)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spokenLabel)
            } else {
                Button(action: select) {
                    CalendarDayMark(
                        date: date, titles: titles, isToday: isToday, isFuture: isFuture, isSelected: isSelected)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(spokenLabel)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        // Seven columns share the screen width, so they stop growing before the accessibility sizes.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// "Wednesday 14 October, Push, Treadmill Walk".
    private var spokenLabel: String {
        let day = [
            date.formatted(.dateTime.weekday(.wide)),
            date.formatted(.dateTime.day()),
            date.formatted(.dateTime.month(.wide)),
        ].joined(separator: " ")
        return ([day] + (isToday ? ["today"] : []) + titles).joined(separator: ", ")
    }
}

/// What a day looks like. A view of its own, so that its sizes follow the cell's limit on text size.
private struct CalendarDayMark: View {
    let date: Date
    let titles: [String]
    let isToday: Bool
    let isFuture: Bool
    let isSelected: Bool

    @ScaledMetric private var circle = 34

    var body: some View {
        VStack(spacing: 2) {
            Text(date, format: .dateTime.day())
                .font(.body.bold().monospacedDigit())
                .foregroundStyle(digits)
                .frame(width: circle, height: circle)
                .background(titles.isEmpty ? .clear : Theme.accent, in: .circle)
                .overlay {
                    if isToday {
                        // Outside the orange, so both show.
                        Circle()
                            .strokeBorder(Theme.bright, lineWidth: 2)
                            .padding(titles.isEmpty ? 0 : -3)
                    }
                }
                .padding(.top, 3)
            // Kept without a title too, so every row of the month is as high.
            Text(caption)
                .font(.caption2.bold())
                .foregroundStyle(Theme.warm)
                // A longer title takes a second line, so that it isn't cut off.
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
        }
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(isSelected ? Theme.raised : .clear, in: .rect(cornerRadius: 12))
        .contentShape(.rect)
    }

    private var caption: String {
        switch titles.count {
        case 0: " "
        case 1: titles[0]
        default: "\(titles.count) done"
        }
    }

    private var digits: Color {
        if !titles.isEmpty { return Theme.onAccent }
        return isFuture ? Theme.secondaryText.opacity(0.5) : Theme.bright
    }
}

#Preview {
    HStack(spacing: 0) {
        CalendarDayCell(date: .now, titles: ["Push"], isToday: false, isFuture: false, isSelected: false) {}
        CalendarDayCell(date: .now, titles: ["Push", "Walk"], isToday: false, isFuture: false, isSelected: true) {}
        CalendarDayCell(date: .now, titles: [], isToday: true, isFuture: false, isSelected: false) {}
        CalendarDayCell(date: .now, titles: ["Legs"], isToday: true, isFuture: false, isSelected: false) {}
        CalendarDayCell(date: .now, titles: [], isToday: false, isFuture: true, isSelected: false) {}
    }
    .padding()
    .background(Theme.background)
}
