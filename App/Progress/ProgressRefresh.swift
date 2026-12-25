import Combine
import SwiftData
import SwiftUI
import WorkoutCore

/// Reads a Progress screen's values when they may have changed, and only while the screen is on show.
struct ProgressRefresh: ViewModifier {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @State private var isVisible = false
    /// The read waiting for the current save, or several in a row, to finish.
    @State private var pendingRead: Task<Void, Never>?

    let read: () -> Void

    func body(content: Content) -> some View {
        content
            .onAppear {
                isVisible = true
                readIfShown()
            }
            .onDisappear {
                isVisible = false
                pendingRead?.cancel()
                pendingRead = nil
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { readIfShown() }
            }
            // The live workout covers the tab without `onDisappear`, and saves on every tick.
            .onChange(of: appState.presentedWorkout == nil) { _, isClosed in
                if isClosed { readIfShown() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
                readIfShown()
            }
            // Arrives inside `save`, on the main actor like every save of the main context.
            .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave, object: modelContext)) { _ in
                readSoon()
            }
    }

    private var isShown: Bool {
        isVisible && scenePhase != .background && appState.presentedWorkout == nil
    }

    private func readIfShown() {
        if isShown { read() }
    }

    /// Reads once the current work on the main actor, with all its saves, is done.
    private func readSoon() {
        guard isShown, pendingRead == nil else { return }
        pendingRead = Task {
            guard !Task.isCancelled else { return }
            pendingRead = nil
            readIfShown()
        }
    }
}

extension View {
    /// Calls `read` when the screen appears, the app returns to the foreground, a new day starts, or something is saved.
    func refreshingProgress(_ read: @escaping () -> Void) -> some View {
        modifier(ProgressRefresh(read: read))
    }
}
