import SwiftUI

/// Shown instead of the app when the data store can't be opened (for example a failed upgrade).
/// The store file is left untouched so nothing is lost.
struct StoreErrorView: View {
    let message: String
    /// Whether there is a backup in the folder the user has chosen.
    let hasBackups: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Label("Something went wrong", systemImage: "exclamationmark.triangle.fill")
                    .font(.title2.bold())
                    .foregroundStyle(Theme.accent)
                Text("Your data couldn't be opened. Nothing was deleted. Please send this to Claude:")
                if hasBackups {
                    Text("Your backups in iCloud Drive are not affected.")
                }
                Text(message)
                    .font(.footnote.monospaced())
                    .textSelection(.enabled)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.surface, in: .rect(cornerRadius: 12))
            }
            .padding()
        }
        .foregroundStyle(Theme.bright)
        .background(Theme.background)
        .fontWidth(.condensed)
    }
}

#Preview {
    StoreErrorView(message: "SwiftDataError(unknownDataStoreSchema)", hasBackups: true)
}
