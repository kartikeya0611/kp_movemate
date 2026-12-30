import SwiftUI

/// The first screen of a new or reinstalled app, before anything is loaded: restore, or start new?
struct WelcomeView: View {
    /// Whether a restore was begun and didn't finish.
    let wasCutOff: Bool
    /// Why starting new didn't work.
    let problem: String?
    /// Whether Start new was tapped. It must not be tapped again.
    let isStarting: Bool
    let restore: () -> Void
    let startNew: () -> Void

    var body: some View {
        RestorePage {
            if wasCutOff {
                Text("Restoring didn't finish. Your backup is unchanged, so you can try again.")
                    .foregroundStyle(Theme.bright)
                    .padding(.bottom, 14)
            }
            RestorePageTitle(title: "Welcome")
            Text("Used Workout before? Bring everything back from your backup.")
            if let problem {
                Text(problem)
                    .foregroundStyle(Theme.softRed)
            }
        } buttons: {
            if isStarting {
                ProgressView()
                    .frame(minHeight: 50)
            } else {
                AccentButton(title: "Restore from backup", action: restore)
                AccentTextButton(title: "Start new", action: startNew)
            }
        }
    }
}

#if DEBUG
#Preview("Welcome") {
    WelcomeView(wasCutOff: false, problem: nil, isStarting: false, restore: {}, startNew: {})
}

#Preview("After a cut-off") {
    WelcomeView(wasCutOff: true, problem: nil, isStarting: false, restore: {}, startNew: {})
}

#Preview("Starting new failed") {
    WelcomeView(
        wasCutOff: false, problem: "Starting new didn't work. Nothing has changed.", isStarting: false, restore: {},
        startNew: {})
}
#endif
