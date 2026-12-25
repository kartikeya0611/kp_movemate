import SwiftUI
import WorkoutCore

/// Shows the screen that fits the store's state, and does the waiting the screens share: redrawing when
/// a rest ends, and sending edits a moment after the last one.
struct WatchRootView: View {
    let store: WatchStore

    /// Moved forward to redraw at a time when nothing in the store changes.
    @State private var redrawnAt = Date.now

    var body: some View {
        let now = max(redrawnAt, .now)
        NavigationStack {
            screen(at: now)
                .toolbar {
                    if store.isOffline(at: now) {
                        ToolbarItem(placement: .topBarLeading) {
                            Label("Phone not connected", systemImage: "iphone.slash")
                                .labelStyle(.iconOnly)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
        }
        .task(id: store.nextChange(after: now)) {
            await redraw(at: store.nextChange(after: now))
        }
        // Up here and not on the set and rest screens, so switching between them doesn't lose the edit's delay.
        .task(id: store.lastUnsentEditAt) {
            await sendEditsSoon()
        }
    }

    @ViewBuilder
    private func screen(at date: Date) -> some View {
        switch store.screen(at: date) {
        case .noWorkout:
            message("Start a workout on your iPhone", systemImage: "dumbbell.fill")
        case .allDone:
            message("All sets done. Finish on your iPhone.", systemImage: "checkmark.circle.fill")
        case .set(let current, next: _):
            placeholder(current.title, for: current)
        case .rest(_, let next):
            placeholder("Rest", for: next)
        }
    }

    private func message(_ text: LocalizedStringKey, systemImage: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.title2)
                .foregroundStyle(WatchTheme.lime)
                .accessibilityHidden(true)
            Text(text)
                .font(.headline)
                .multilineTextAlignment(.center)
        }
    }

    /// Stands in for the set and rest screens until they are built.
    private func placeholder(_ title: String, for queued: QueuedSet?) -> some View {
        VStack {
            Text(title)
                .font(.headline)
            if let queued {
                Text(queued.slot.name)
                Text(queued.valuesText)
            }
        }
        .multilineTextAlignment(.center)
    }

    /// Redraws just after `change`, when the store gives a different answer.
    private func redraw(at change: Date?) async {
        guard let change else { return }
        let redrawTime = change.addingTimeInterval(0.1)
        do {
            try await Task.sleep(for: .seconds(max(0, redrawTime.timeIntervalSinceNow)))
        } catch {
            return // something else changed first
        }
        redrawnAt = max(redrawTime, .now)
    }

    /// Sends the edits 1 s after the last one. A new edit cancels this and starts it again.
    private func sendEditsSoon() async {
        guard store.lastUnsentEditAt != nil else { return }
        do {
            try await Task.sleep(for: .seconds(1))
        } catch {
            return
        }
        store.flushEdits(now: .now)
    }
}

#Preview("Set") {
    WatchRootView(store: SampleWorkout.makeStore(.set))
}
