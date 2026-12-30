import SwiftData
import SwiftUI
import WorkoutCore

/// This week on the Plan tab: the days with a workout, the body with what is trained and what is next, a card for each
/// plan day, and the button that starts the next one. `notices` come first and scroll with the rest.
struct PlanWeekView<Notices: View>: View {
    private let days: [PlanDay]
    private let now: Date
    private let zoom: Namespace.ID
    private let notices: Notices
    /// This week's finished workouts.
    @Query private var workouts: [Workout]

    /// `days` in plan order, none of them deleted. `zoom` is where a card grows into its day's screen.
    init(days: [PlanDay], now: Date, zoom: Namespace.ID, @ViewBuilder notices: () -> Notices) {
        self.days = days
        self.now = now
        self.zoom = zoom
        self.notices = notices()
        let week = CalendarWeek.interval(containing: now)
        let start = week.start
        let end = week.end
        _workouts = Query(filter: #Predicate<Workout> {
            $0.finishedAt != nil && $0.startedAt >= start && $0.startedAt < end
        })
    }

    var body: some View {
        let week = PlanWeek(days: days, workouts: workouts, now: now, targets: BodyLibrary.targets)
        ScrollView {
            VStack(spacing: 12) {
                notices
                WeekRow(now: now, workoutDates: week.workoutDates)
                WeekBody(trained: week.trained, next: week.next)
                BodyLegend(next: week.next?.name)
                DayCardRow(days: days, week: week, zoom: zoom)
            }
            .padding(.horizontal)
            .padding(.bottom, 12)
        }
        .safeAreaInset(edge: .bottom) {
            PlanBottomBar(next: week.next)
        }
    }
}

/// The body from both sides: orange where it was trained this week, a white line around what the next day trains.
/// All of it is one button that opens the muscle map.
private struct WeekBody: View {
    let trained: Set<BodyPart>
    /// Nil when every day is done.
    let next: PlanDay?

    var body: some View {
        let nextParts = next.map { TrainedParts.parts(of: $0, targets: BodyLibrary.targets) } ?? []
        NavigationLink(value: PlanRoute.muscles) {
            // The drawings have empty margins. They overlap here and reach past the page, so that the figures get
            // the room.
            HStack(spacing: -56) {
                BodyView(side: .front, lit: trained, outlined: nextParts)
                BodyView(side: .back, lit: trained, outlined: nextParts)
            }
            .frame(height: 330)
            .padding(.horizontal, -40)
            .padding(.top, -16)
            .padding(.bottom, -23)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spokenLabel(nextParts: nextParts))
        .accessibilityHint("Opens the muscle map")
    }

    /// "Trained this week: chest, side shoulder. Next: quads, glutes".
    private func spokenLabel(nextParts: Set<BodyPart>) -> String {
        let done = trained.isEmpty ? String(localized: "nothing yet") : Muscle.words(for: trained)
        let sentence = String(localized: "Trained this week: \(done)")
        if next == nil { return String(localized: "\(sentence). Week done") }
        guard !nextParts.isEmpty else { return sentence }
        return String(localized: "\(sentence). Next: \(Muscle.words(for: nextParts))")
    }
}
