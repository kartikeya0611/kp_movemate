import SwiftUI

/// The small "per side" label on exercises done one side at a time.
struct PerSideTag: View {
    var body: some View {
        Text("per side")
            .font(.caption2.bold())
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .overlay {
                RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.accent.opacity(0.6))
            }
    }
}
