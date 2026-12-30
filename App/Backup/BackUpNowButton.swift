import SwiftUI
import WorkoutCore

/// "Back up now" on the Backup screen. It also says that a backup is under way, or for 2 seconds that nothing had
/// changed.
struct BackUpNowButton: View {
    let isRunning: Bool
    let backUpNow: () async -> BackupRunner.Outcome?

    @State private var isUpToDate = false

    var body: some View {
        Button(action: start) {
            Text(title)
                .font(.headline)
                .foregroundStyle(isRunning ? Theme.secondaryText : Theme.accent)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 50)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(isRunning)
        .task(id: isUpToDate) {
            guard isUpToDate else { return }
            // Ends early only when the screen closes, and then the words may go too.
            try? await Task.sleep(for: .seconds(2))
            isUpToDate = false
        }
    }

    private var title: LocalizedStringKey {
        if isRunning { "Backing up…" } else if isUpToDate { "Up to date" } else { "Back up now" }
    }

    private func start() {
        isUpToDate = false
        // Goes on if the screen is closed meanwhile.
        Task { isUpToDate = await backUpNow() == .upToDate }
    }
}
