import SwiftUI
import WorkoutCore

/// The Backup screen once a folder is chosen: what is wrong, if anything, the last backup, and what can be done.
struct BackupStatusList: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let status: BackupStatus
    let folderName: String
    let isRunning: Bool
    let isChoosing: Bool
    let refusal: String?
    let chooseFolder: () -> Void
    let backUpNow: () async -> BackupRunner.Outcome?
    /// Nil when the app holds something of the user's, which a restore would replace.
    let restore: (() -> Void)?

    var body: some View {
        List {
            if let problem = status.problem {
                Section {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(problem.title)
                            .foregroundStyle(Theme.softRed)
                        Text(problem.advice)
                            .font(.footnote)
                            .foregroundStyle(Theme.secondaryText)
                    }
                    .accessibilityElement(children: .combine)
                }
                .cardRows()
            }

            Section {
                ValueRow("Last backup", value: status.lastBackup)
                    .accessibilityElement(children: .combine)
                if let upload = status.upload {
                    uploadRow(upload)
                }
                folderRow
            } footer: {
                if let refusal {
                    Text(refusal)
                        .foregroundStyle(Theme.softRed)
                }
            }
            .cardRows()

            Section {
                VStack(spacing: 8) {
                    if status.offersFolder {
                        AccentButton(title: "Choose folder", isWorking: isChoosing, action: chooseFolder)
                    } else {
                        BackUpNowButton(isRunning: isRunning, backUpNow: backUpNow)
                    }
                    if let restore {
                        AccentTextButton(title: "Restore from backup", action: restore)
                    }
                }
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
    }

    private func uploadRow(_ upload: BackupStatus.Upload) -> some View {
        LabeledContent("In iCloud") {
            // With very large text the value stands under the name, on the left.
            VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                Text(upload.text)
                if case .waiting(let reason?) = upload {
                    Text(reason)
                        .font(.footnote)
                }
            }
            .foregroundStyle(Theme.secondaryText)
        }
        .accessibilityElement(children: .combine)
    }

    /// Tapping it changes the folder. Not while the button below asks for that.
    @ViewBuilder private var folderRow: some View {
        if status.offersFolder {
            ValueRow("Folder", value: folderName)
                .accessibilityElement(children: .combine)
        } else {
            Button(action: chooseFolder) {
                LabeledContent("Folder") {
                    HStack(spacing: 6) {
                        // With very large text the row's name stands above this, and the arrow stays at the edge.
                        Text(folderName)
                            .frame(
                                maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil, alignment: .leading)
                        if isChoosing {
                            ProgressView()
                        } else {
                            Image(systemName: "chevron.right")
                                .font(.footnote.bold())
                                .accessibilityHidden(true)
                        }
                    }
                    .foregroundStyle(Theme.secondaryText)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
        }
    }
}
