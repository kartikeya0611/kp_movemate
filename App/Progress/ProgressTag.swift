import SwiftUI

/// A small lime label: "+5 kg" or "Record".
struct ProgressTag: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote.bold())
            .foregroundStyle(Theme.lime)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Theme.lime.opacity(0.17), in: .rect(cornerRadius: 9))
    }
}
