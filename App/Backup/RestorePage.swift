import SwiftUI

/// A screen of the way to a restored app that has only a few words and buttons, in the middle. It scrolls when large text
/// needs more room.
struct RestorePage<Words: View, Buttons: View>: View {
    @ViewBuilder let words: Words
    @ViewBuilder let buttons: Buttons

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                VStack(spacing: 14) {
                    words
                }
                .foregroundStyle(Theme.secondaryText)
                .padding(.bottom, 12)
                buttons
            }
            .multilineTextAlignment(.center)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
        .background(Theme.background)
    }
}
