import SwiftUI

/// While backups are looked for, downloaded and checked. On a new phone iCloud may still be bringing the list.
struct LookingForBackupsView: View {
    var body: some View {
        RestorePage {
            ProgressView()
            RestorePageTitle(title: "Looking for backups…")
            Text("Not the date you expect? Give iCloud a few minutes.")
        } buttons: {}
    }
}
