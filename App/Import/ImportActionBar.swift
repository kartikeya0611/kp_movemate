import SwiftUI

/// The buttons pinned to the bottom of the Import sheet once a file was read: the orange Import button (only on a preview) and Cancel.
struct ImportActionBar: View {
    var canImport = false
    var importFile: (() -> Void)?
    let title: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        VStack(spacing: 4) {
            if let importFile {
                if !canImport {
                    Text("Nothing to change")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText)
                }
                Button(action: importFile) {
                    Text("Import")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(canImport ? Theme.accent : Theme.surface, in: .rect(cornerRadius: 16))
                        .foregroundStyle(canImport ? Theme.onAccent : Theme.secondaryText)
                }
                .buttonStyle(.plain)
                .disabled(!canImport)
            }
            Button(action: action) {
                Text(title)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(.rect)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }
}
