import SwiftData
import SwiftUI
import WorkoutCore

/// The plan's days as cards. Up to five share the width; with more, or with very large text, the row scrolls sideways.
struct DayCardRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// In plan order, none of them deleted.
    let days: [PlanDay]
    let week: PlanWeek
    /// Where a card grows into its day's screen.
    let zoom: Namespace.ID

    var body: some View {
        if days.count > 5 || dynamicTypeSize.isAccessibilitySize {
            ScrollView(.horizontal) {
                cards(minWidth: 96)
            }
            .scrollIndicators(.hidden)
            // The cards slide out at the edge of the screen, not at the page's margin.
            .scrollClipDisabled()
        } else {
            cards(minWidth: nil)
        }
    }

    private func cards(minWidth: CGFloat?) -> some View {
        HStack(spacing: 5) {
            ForEach(days) { day in
                NavigationLink(value: PlanRoute.day(day)) {
                    PlanDayCard(day: day, status: status(of: day))
                }
                .buttonStyle(.plain)
                .matchedTransitionSource(id: day.persistentModelID, in: zoom)
                .frame(minWidth: minWidth)
            }
        }
        // All as high as the highest.
        .fixedSize(horizontal: false, vertical: true)
    }

    private func status(of day: PlanDay) -> PlanDayCard.Status {
        if week.done.contains(day.persistentModelID) { return .done }
        return day.persistentModelID == week.next?.persistentModelID ? .next : .later
    }
}
