import Combine
import SwiftData
import SwiftUI
import WorkoutCore

/// The History tab: finished workouts, newest first, loaded 20 at a time as you scroll.
/// Tapping a card opens its detail; Finish on the active workout opens the new workout here. The calendar and the Backup
/// screen open from the buttons at the top, the Backup screen from the line on the Plan tab too.
struct HistoryView: View {
    @Environment(AppState.self) private var appState
    /// Nil in previews and in UI tests that aren't about backups. Then there is no Backup button.
    @Environment(BackupController.self) private var backupController: BackupController?
    /// How many workouts the list fetches; grows by 20 when the last card scrolls into view.
    @State private var limit = 20
    @State private var path: [HistoryRoute] = []
    @Environment(\.scenePhase) private var scenePhase
    /// Decides which dates show their year; refreshed at midnight and when the app comes back to the foreground.
    @State private var now = Date.now

    var body: some View {
        NavigationStack(path: $path) {
            HistoryList(limit: limit, now: now) { limit += 20 }
                .background(Theme.background)
                .navigationTitle("History")
                .resumeBarInset()
                .navigationDestination(for: HistoryRoute.self) { route in
                    switch route {
                    case .workout(let workout):
                        WorkoutDetailView(workout: workout, now: now)
                    case .backup:
                        BackupView()
                    case .calendar:
                        CalendarView { path.append(.workout($0)) }
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Calendar", systemImage: "calendar") { path = [.calendar] }
                            .tint(Theme.bright)
                    }
                    if backupController != nil {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Backup") { path = [.backup] }
                                .tint(Theme.bright)
                        }
                    }
                }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            now = .now
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { now = .now }
        }
        .onChange(of: appState.historyFocus, initial: true) {
            openFocus()
        }
    }

    /// Shows the workout Finish just saved, or the Backup screen, on top of the list.
    private func openFocus() {
        guard let route = appState.historyFocus else { return }
        appState.historyFocus = nil
        path = [route]
    }
}

#Preview {
    HistoryView()
        .modelContainer(PreviewPlan.container)
        .environment(AppState())
        .task { _ = PreviewPlan.finishedWorkout() }
}
