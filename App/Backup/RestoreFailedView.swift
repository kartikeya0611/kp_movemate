import SwiftUI

/// When a restore didn't work and the store is as it was.
struct RestoreFailedView: View {
    let tryAgain: () -> Void
    /// Nil when there is no other, or an app in use is behind this. Then Cancel leads back.
    let showOlder: (() -> Void)?
    /// Nil when an app in use is behind this.
    let startNew: (() -> Void)?

    var body: some View {
        RestorePage {
            Text("Restoring didn't work. Nothing has changed.")
                .foregroundStyle(Theme.bright)
        } buttons: {
            AccentButton(title: "Try again", action: tryAgain)
            if let showOlder {
                AccentTextButton(title: "Older backups", action: showOlder)
            }
            if let startNew {
                AccentTextButton(title: "Start new", action: startNew)
            }
        }
    }
}
