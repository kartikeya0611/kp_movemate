import SwiftUI

/// The small "per side" label on exercises done one side at a time.
struct PerSideTag: View {
    var body: some View {
        Text("per side")
            .font(.caption2.bold())
            .foregroundStyle(Theme.bright)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Theme.control, in: .rect(cornerRadius: 5))
    }
}
