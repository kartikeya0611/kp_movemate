import SwiftUI

/// The large words on a `RestorePage`.
struct RestorePageTitle: View {
    let title: LocalizedStringKey

    var body: some View {
        Text(title)
            .font(.title2.bold())
            .foregroundStyle(Theme.bright)
            .accessibilityAddTraits(.isHeader)
    }
}
