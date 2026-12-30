import SwiftUI

/// The Backup screen before a folder is chosen: what is saved, who can read it, and what to do.
struct BackupSetupView: View {
    let isChoosing: Bool
    let refusal: String?
    let chooseFolder: () -> Void
    /// Nil when the app holds something of the user's, which a restore would replace.
    let restore: (() -> Void)?

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Text("Keep your workouts safe")
                    .font(.title2.bold())
                    .foregroundStyle(Theme.bright)
                    .accessibilityAddTraits(.isHeader)
                Text("The app saves a copy of your workouts, notes, plan and body measurements to a folder in iCloud Drive.")
                Text("Anyone who can open your iCloud Drive can read it.")
                Text("In the next screen, make a folder such as Workout Backups, then open it.")
                if let refusal {
                    Text(refusal)
                        .foregroundStyle(Theme.softRed)
                }
                VStack(spacing: 8) {
                    AccentButton(title: "Choose folder", isWorking: isChoosing, action: chooseFolder)
                    if let restore {
                        AccentTextButton(title: "Restore from backup", action: restore)
                    }
                }
                .padding(.top, 6)
            }
            .foregroundStyle(Theme.secondaryText)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
            .padding(.vertical, 60)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}
