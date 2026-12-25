import SwiftUI

/// Shown when reading failed and there is nothing earlier to show, so it doesn't look like lost history.
struct ProgressFailedView: View {
    var body: some View {
        ContentUnavailableView("Couldn't Load Progress", systemImage: "exclamationmark.triangle")
    }
}
