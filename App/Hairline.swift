import SwiftUI

/// The thin line between rows on a card.
struct Hairline: View {
    var body: some View {
        Theme.raised
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}
