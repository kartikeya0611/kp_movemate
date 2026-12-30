import SwiftData
import SwiftUI
import WorkoutCore

/// This week on the Plan tab: the days with a workout, the body with what is trained and what is next, a card for each
/// plan day, and the button that starts the next one. `notices` come first and scroll with the rest.
///
/// The first time it is seen after a workout, the muscles that got a stronger colour by it fill, then the white line
/// draws itself around the next day's, then that day's card gets its line. Leaving the screen ends this at once.
struct PlanWeekView<Notices: View>: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverIsOn
    @Environment(\.scenePhase) private var scenePhase
    private let days: [PlanDay]
    private let now: Date
    private let zoom: Namespace.ID
    private let notices: Notices
    /// This week's finished workouts.
    @Query private var workouts: [Workout]
    /// The animation, while it plays.
    @State private var motion: BodyMotion?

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
        let nextParts = week.next.map { TrainedParts.parts(of: $0, targets: BodyLibrary.targets) } ?? []
        let coming = coming
        let shown = shownMotion(steps: week.steps, nextParts: nextParts)
        let isWaiting = coming != nil || shown != nil
        ScrollView {
            VStack(spacing: 12) {
                notices
                WeekRow(now: now, workoutDates: week.workoutDates)
                WeekBody(
                    steps: week.steps, next: week.next, nextParts: nextParts, coming: coming, motion: shown)
                    // The still body takes over from the moving one, which looks the same: only the card fades.
                    .animation(nil, value: isWaiting)
                BodyLegend(next: week.next?.name)
                DayCardRow(days: days, week: week, outlinesNext: !isWaiting, zoom: zoom)
            }
            .padding(.horizontal)
            .padding(.bottom, 12)
        }
        .safeAreaInset(edge: .bottom) {
            PlanBottomBar(next: week.next)
        }
        // Whatever ends the view or changes this also ends the waiting inside. `new` stays the same when `coming` begins
        // to move.
        .task(id: Run(
            isSeen: appState.planIsInView && scenePhase != .background, isStill: isStill,
            new: coming ?? motion?.filling)
        ) {
            await play(coming, nextParts: nextParts)
        }
    }

    // MARK: - After a workout

    private struct Run: Equatable {
        let isSeen: Bool
        let isStill: Bool
        /// So that it also starts for a workout finished while Plan is seen, and starts anew if what will fill changes
        /// before it does.
        let new: [BodyPart: PlanWeek.Rise]?
    }

    /// Whether to show the end without moving.
    private var isStill: Bool { reduceMotion || voiceOverIsOn }

    /// What will fill once the screen is seen, empty if only the line will be drawn. Nil when nothing will play: no workout
    /// was finished since, or it is not in this week.
    private var coming: [BodyPart: PlanWeek.Rise]? {
        guard !isStill, !appState.finishedSincePlan.isEmpty else { return nil }
        return PlanWeek.added(
            by: appState.finishedSincePlan, in: workouts, now: now, targets: BodyLibrary.targets)
    }

    /// `motion` with what is true now: a part ends in the colour it has now, and one that lost its sets must not
    /// light up.
    private func shownMotion(steps: [BodyPart: Int], nextParts: Set<BodyPart>) -> BodyMotion? {
        guard let motion, !isStill else { return nil }
        let filling = motion.filling.reduce(into: [BodyPart: PlanWeek.Rise]()) { rises, entry in
            guard let step = steps[entry.key], step > entry.value.from else { return }
            rises[entry.key] = PlanWeek.Rise(from: entry.value.from, to: step)
        }
        return BodyMotion(filling: filling, outlined: nextParts, start: motion.start)
    }

    private func play(_ coming: [BodyPart: PlanWeek.Rise]?, nextParts: Set<BodyPart>) async {
        guard appState.planIsInView, scenePhase != .background else { return }
        guard let coming, !(coming.isEmpty && nextParts.isEmpty) else {
            appState.planShowsFinished()
            return
        }
        // First as it was before the workout. What comes in between, a file or a tap on a card, leaves it for later.
        guard (try? await Task.sleep(for: .seconds(0.4))) != nil else { return }
        // Together: from here on it doesn't come again.
        let motion = BodyMotion(filling: coming, outlined: nextParts, start: .now)
        self.motion = motion
        appState.planShowsFinished()
        do {
            try await Task.sleep(for: .seconds(motion.length))
            withAnimation(.easeOut(duration: 0.3)) { self.motion = nil }
        } catch {
            // Another tab, a page or a sheet, or the app was left. By now the next run may have begun.
            if self.motion == motion { self.motion = nil }
        }
    }
}

/// The body from both sides: a stronger orange where it got more sets this week, a white line around what the
/// next day trains.
/// All of it is one button that opens the muscle map.
private struct WeekBody: View {
    /// `PlanWeek.steps`.
    let steps: [BodyPart: Int]
    /// Nil when every day is done.
    let next: PlanDay?
    let nextParts: Set<BodyPart>
    /// Parts about to fill; not nil means that nothing is outlined yet.
    let coming: [BodyPart: PlanWeek.Rise]?
    let motion: BodyMotion?

    var body: some View {
        let isStill = coming == nil && motion == nil
        NavigationLink(value: PlanRoute.muscles) {
            BodyPair(outlined: isStill ? nextParts : [], colours: colours, motion: motion)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spokenLabel)
        .accessibilityHint("Opens the muscle map")
    }

    /// What fills, or is about to, has the colour from before the workout.
    private var colours: [BodyPart: Color] {
        let rising = motion?.filling ?? coming ?? [:]
        return Dictionary(uniqueKeysWithValues: steps.compactMap { part, step in
            SetShade.colour(step: rising[part]?.from ?? step).map { (part, $0) }
        })
    }

    /// "Trained this week: chest, side shoulder. Next: quads, glutes".
    private var spokenLabel: String {
        let done = steps.isEmpty ? String(localized: "nothing yet") : Muscle.words(for: Set(steps.keys))
        let sentence = String(localized: "Trained this week: \(done)")
        if next == nil { return String(localized: "\(sentence). Week done") }
        guard !nextParts.isEmpty else { return sentence }
        return String(localized: "\(sentence). Next: \(Muscle.words(for: nextParts))")
    }
}
