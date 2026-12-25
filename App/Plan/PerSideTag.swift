import SwiftUI

/// The small "per side" label on exercises done one side at a time.
struct PerSideTag: View {
    var body: some View {
        Text("per side")
            .font(.caption2.bold())
            .foregroundStyle(Theme.lime)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .overlay {
                RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.lime.opacity(0.6))
            }
    }
}
