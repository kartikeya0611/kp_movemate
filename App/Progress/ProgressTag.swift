import SwiftUI

/// A small orange label: "Record".
struct ProgressTag: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote.bold())
            .foregroundStyle(Theme.warm)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Theme.accent.opacity(0.17), in: .rect(cornerRadius: 9))
    }
}
