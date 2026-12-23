import SwiftUI

/// Shown on the workout screen while a file opened from outside is waiting to be imported.
struct PendingImportBanner: View {
    var body: some View {
        Label("Muse file ready to import — finish or close the workout to review it",
              systemImage: "square.and.arrow.down")
            .font(.subheadline)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Theme.surface, in: .rect(cornerRadius: 14))
            .padding(.horizontal)
            .padding(.vertical, 6)
    }
}

#Preview {
    PendingImportBanner()
        .preferredColorScheme(.dark)
}
