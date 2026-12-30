import SwiftData
import SwiftUI
import WorkoutCore

/// The Plan tab: this week in `PlanWeekView`, or `EmptyPlanView` for a plan without days.
struct PlanHomeView: View {
    @Environment(AppState.self) private var appState
    @Environment(MuseConnector.self) private var museConnector: MuseConnector?
    @Environment(BackupController.self) private var backupController: BackupController?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Unsorted, and may still hold a day deleted a moment ago; the screen shows `days`.
    @Query private var storedDays: [PlanDay]
    @State private var blocked: BlockedWorkoutStart?
    /// Decides which week is shown.
    @State private var now = Date.now
    @Namespace private var zoom

    var body: some View {
        @Bindable var appState = appState
        let days = days
        NavigationStack(path: $appState.planPath) {
            Group {
                if days.isEmpty {
                    ScrollView {
                        VStack(spacing: 12) {
                            notices
                            EmptyPlanView()
                        }
                        .padding()
                    }
                    .resumeBarInset()
                } else {
                    PlanWeekView(days: days, now: now, zoom: zoom) { notices }
                }
            }
            .background(Theme.background)
            .refreshesNow($now)
            .navigationTitle("This week")
            .toolbarTitleDisplayMode(.inlineLarge)
            .navigationDestination(for: PlanRoute.self) { route in
                switch route {
                case .day(let day):
                    if reduceMotion {
                        DayDetailView(day: day)
                    } else {
                        DayDetailView(day: day)
                            .navigationTransition(.zoom(sourceID: day.persistentModelID, in: zoom))
                    }
                case .calendar:
                    CalendarView { appState.planPath.append(.workout($0)) }
                case .muscles:
                    MuscleMapView()
                case .workout(let workout):
                    WorkoutDetailView(workout: workout, now: now)
                }
            }
            .toolbar {
                if offersEmptyWorkout {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Empty Workout", systemImage: "plus", action: startEmpty)
                            .tint(Theme.bright)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit Plan", systemImage: "pencil") {
                        appState.planEditor = .plan
                    }
                    .tint(Theme.bright)
                }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Muse") {
                        appState.importRequest = ImportRequest()
                    }
                    .tint(Theme.bright)
                }
            }
            .blockedWorkoutStartDialog($blocked)
        }
    }

    /// A line each about Muse and the backups, if there is anything to say.
    @ViewBuilder private var notices: some View {
        if let notice = museConnector?.notice {
            MusePlanLine(notice: notice) { open(notice) }
        }
        if let notice = backupController?.notice {
            BackupPlanLine(notice: notice, open: appState.openBackup)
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

    /// Only for UI tests, which need a workout without a plan day: every new workout starts from one.
    private var offersEmptyWorkout: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("-uiTestInMemory") && arguments.contains("-uiTestEmptyWorkout")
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
