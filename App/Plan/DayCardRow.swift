import SwiftData
import SwiftUI
import WorkoutCore

/// The plan's days as cards. Up to five share the width; with more, or with very large text, the row scrolls sideways,
/// to the "Next" card when it appears and when another day becomes next.
struct DayCardRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position = ScrollPosition(idType: PersistentIdentifier.self)

    /// In plan order, none of them deleted.
    let days: [PlanDay]
    let week: PlanWeek
    /// False while the body still draws what is next: the "Next" card then waits for its line.
    let outlinesNext: Bool
    /// Where a card grows into its day's screen.
    let zoom: Namespace.ID

    var body: some View {
        if days.count > 5 || dynamicTypeSize.isAccessibilitySize {
            ScrollView(.horizontal) {
                cards(minWidth: 96)
            }
            .scrollPosition($position)
            .onAppear(perform: showNext)
            .onChange(of: week.next?.persistentModelID) {
                withAnimation(reduceMotion ? nil : .default, showNext)
            }
            .scrollIndicators(.hidden)
            // The cards slide out at the edge of the screen, not at the page's margin.
            .scrollClipDisabled()
        } else {
            cards(minWidth: nil)
        }
    }

    /// Puts the "Next" card in the middle, or as near to it as the ends of the row allow.
    private func showNext() {
        guard let next = week.next else { return }
        position.scrollTo(id: next.persistentModelID, anchor: .center)
    }

    private func cards(minWidth: CGFloat?) -> some View {
        HStack(spacing: 5) {
            ForEach(days) { day in
                NavigationLink(value: PlanRoute.day(day)) {
                    PlanDayCard(day: day, status: status(of: day), isOutlined: outlinesNext)
                }
                .buttonStyle(.plain)
                .matchedTransitionSource(id: day.persistentModelID, in: zoom)
                .frame(minWidth: minWidth)
                // The scroll position doesn't find a card by the `ForEach`'s identity alone.
                .id(day.persistentModelID)
            }
        }
        // What `showNext` finds the cards by.
        .scrollTargetLayout()
        // All as high as the highest.
        .fixedSize(horizontal: false, vertical: true)
    }

    private func status(of day: PlanDay) -> PlanDayCard.Status {
        if week.done.contains(day.persistentModelID) { return .done }
        return day.persistentModelID == week.next?.persistentModelID ? .next : .later
    }
}
