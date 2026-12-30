import SwiftUI

extension View {
    /// The look of a list's rows: cards with the thin line of `Hairline` between them. Use it on a section.
    func cardRows() -> some View {
        listRowBackground(Theme.surface)
            .listRowSeparatorTint(Theme.raised)
    }
}

/// A section's heading in the look's secondary colour.
struct SectionTitle: View {
    let title: Text

    init(_ title: LocalizedStringKey) {
        self.title = Text(title)
    }

    init(verbatim title: String) {
        self.title = Text(title)
    }

    var body: some View {
        title.foregroundStyle(Theme.secondaryText)
    }
}

/// A name with its value on the right, the value in the look's secondary colour.
struct ValueRow: View {
    let name: Text
    let value: String

    init(_ name: LocalizedStringKey, value: String) {
        self.name = Text(name)
        self.value = value
    }

    init(verbatim name: String, value: String) {
        self.name = Text(name)
        self.value = value
    }

    var body: some View {
        LabeledContent {
            Text(value)
                .foregroundStyle(Theme.secondaryText)
        } label: {
            name
        }
    }
}
