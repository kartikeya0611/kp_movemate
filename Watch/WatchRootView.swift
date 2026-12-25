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
                .navigationTitle {
                    title(at: now)
                }
                .navigationBarTitleDisplayMode(.inline)
        }
        .task(id: store.nextChange(after: now)) {
            await redraw(at: store.nextChange(after: now))
        }
        // Up here and not on the set and rest screens, so switching between them doesn't lose the edit's delay.
        .task(id: store.lastUnsentEditAt) {
            await sendEditsSoon()
        }
    }

    /// The line beside the clock. The offline icon is part of it and not a toolbar button,
    /// which would take the room that "Set 2 of 3 · L" needs on the 40 mm Watch.
    private func title(at date: Date) -> some View {
        HStack(spacing: 4) {
            if store.isOffline(at: date) {
                Image(systemName: "iphone.slash")
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Phone not connected")
            }
            switch store.screen(at: date) {
            case .set(let current, next: _): Text(current.title)
            case .rest: Text("Rest")
            case .noWorkout, .allDone: EmptyView()
            }
        }
        .font(.footnote)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    @ViewBuilder
    private func screen(at date: Date) -> some View {
        switch store.screen(at: date) {
        case .noWorkout:
            message("Start a workout on your iPhone", systemImage: "dumbbell.fill")
        case .allDone:
            message("All sets done. Finish on your iPhone.", systemImage: "checkmark.circle.fill")
        case .set(let current, let next):
            SetScreen(store: store, current: current, next: next)
                .id(current.row.id)
        case .rest(_, let next):
            restPlaceholder(for: next)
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

    /// Stands in for the rest screen until it is built.
    private func restPlaceholder(for queued: QueuedSet?) -> some View {
        VStack {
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

#Preview("Rest") {
    WatchRootView(store: SampleWorkout.makeStore(.rest))
}
