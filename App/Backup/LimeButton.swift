import SwiftUI

/// The button for the main thing to do on the screens for backups and restoring.
struct LimeButton: View {
    let title: LocalizedStringKey
    /// Turns a wheel. The button still works, as looking at a folder may never end.
    var isWorking = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if isWorking {
                    ProgressView()
                        .tint(.black)
                }
                Text(title)
                    .font(.headline)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(.black)
            .background(Theme.lime, in: .rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}
