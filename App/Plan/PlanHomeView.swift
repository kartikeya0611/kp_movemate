import Combine
import SwiftData
import SwiftUI
import WorkoutCore

/// Home: greeting, this week's strip, and a swipeable card per plan day. A plan without days shows `EmptyPlanView` instead.
struct PlanHomeView: View {
    @Environment(AppState.self) private var appState
    @Environment(MuseConnector.self) private var museConnector: MuseConnector?
    @Environment(BackupController.self) private var backupController: BackupController?
    @Environment(\.modelContext) private var modelContext
    /// Unsorted, and may still hold a day deleted a moment ago; the screen shows `days`.
    @Query private var storedDays: [PlanDay]
    @Query(filter: #Predicate<Workout> { $0.finishedAt != nil })
    private var finished: [Workout]
    @Environment(\.scenePhase) private var scenePhase
    @State private var blocked: BlockedWorkoutStart?
    /// "Today" for the week strip; refreshed at midnight and when the app comes back to the foreground.
    @State private var now = Date.now

    var body: some View {
        @Bindable var appState = appState
        let days = days
        NavigationStack(path: $appState.planPath) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    PlanGreetingView()
                    if let notice = museConnector?.notice {
                        MusePlanLine(notice: notice) { open(notice) }
                    }
                    if let notice = backupController?.notice {
                        BackupPlanLine(notice: notice, open: appState.openBackup)
                    }
                    if days.isEmpty {
                        EmptyPlanView()
                    } else {
                        // Undoing an import deletes workouts; the query can still list them for one update.
                        WeekStripView(planDayCount: days.count, workouts: finished.filter(\.isAlive), now: now)
                        Text("Workouts")
                            .font(.title2.bold())
                        ScrollView(.horizontal) {
                            LazyHStack(spacing: 12) {
                                ForEach(days) { day in
                                    NavigationLink(value: PlanRoute.day(day)) {
                                        PlanDayCard(day: day)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .scrollTargetLayout()
                        }
                        .scrollTargetBehavior(.viewAligned)
                        .scrollIndicators(.hidden)
                    }
                }
                .padding()
            }
            .background(Theme.background)
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
                now = .now
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { now = .now }
            }
            .resumeBarInset()
            .navigationDestination(for: PlanRoute.self) { route in
                switch route {
                case .day(let day):
                    DayDetailView(day: day)
                case .calendar:
                    CalendarView { appState.planPath.append(.workout($0)) }
                case .workout(let workout):
                    WorkoutDetailView(workout: workout, now: now)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Edit Plan", systemImage: "pencil") {
                        appState.planEditor = .plan
                    }
                    .tint(Theme.bright)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Muse", systemImage: "bubble.left") {
                        appState.importRequest = ImportRequest()
                    }
                    .tint(Theme.bright)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Empty Workout", systemImage: "plus", action: startEmpty)
                        .tint(Theme.bright)
                }
            }
            .blockedWorkoutStartDialog($blocked)
        }
    }

    /// The days in plan order, which a database sort can't match for names. Deleted ones are dropped first,
    /// because sorting reads them.
    private var days: [PlanDay] {
        PlanImporter.inPlanOrder(storedDays.filter(\.isAlive))
    }

    /// Why a plan couldn't be used is on the Muse sheet; the rest is under "Plan changes".
    private func open(_ notice: MuseNotice) {
        if notice == .unusable {
            appState.importRequest = ImportRequest()
        } else {
            appState.planChangesAreOpen = true
        }
    }

    private func startEmpty() {
        blocked = WorkoutStarter(appState: appState, context: modelContext).start(.empty)
    }
}

#Preview {
    PlanHomeView()
        .modelContainer(PreviewPlan.container)
        .environment(AppState())
}
