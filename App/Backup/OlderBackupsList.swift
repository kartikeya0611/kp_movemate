import SwiftUI
import WorkoutCore

/// The backups in the folder, newest first, to choose another one. Nothing is downloaded for it.
struct OlderBackupsList: View {
    let lines: [RestoreText.Line]
    /// The file name of the one in the preview.
    let current: String?
    let choose: (String) -> Void

    var body: some View {
        List(lines) { line in
            Button {
                choose(line.fileName)
            } label: {
                LabeledContent {
                    HStack(spacing: 8) {
                        Text(line.workouts)
                            .foregroundStyle(Theme.secondaryText)
                        if line.fileName == current {
                            Image(systemName: "checkmark")
                                .foregroundStyle(Theme.accent)
                                .accessibilityHidden(true)
                        }
                    }
                } label: {
                    Text(line.date)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(line.fileName == current ? .isSelected : [])
            .cardRows()
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Older backups")
        .navigationBarTitleDisplayMode(.inline)
    }
}
