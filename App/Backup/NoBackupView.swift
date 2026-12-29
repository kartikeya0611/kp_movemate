import SwiftUI

/// When the folder has no backup that can be used. It goes by itself as soon as one arrives.
struct NoBackupView: View {
    /// Why those that are there can't be used.
    let reasons: [String]
    let chooseFolder: () -> Void

    var body: some View {
        RestorePage {
            if reasons.isEmpty {
                RestorePageTitle(title: "No backup in this folder yet")
            } else {
                ForEach(reasons, id: \.self) { reason in
                    Text(reason)
                        .foregroundStyle(.primary)
                }
            }
            Text("Not the date you expect? Give iCloud a few minutes.")
        } buttons: {
            LimeButton(title: "Choose another folder", action: chooseFolder)
        }
    }
}
