import SwiftUI

/// "Choose folder" on the Backup screen.
struct ChooseFolderButton: View {
    /// Turns a wheel. The button still works, as looking at a folder may never end.
    let isChoosing: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if isChoosing {
                    ProgressView()
                        .tint(.black)
                }
                Text("Choose folder")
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
