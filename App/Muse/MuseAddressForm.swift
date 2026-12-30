import SwiftUI
import WorkoutCore

/// The inbox's address, the app key and Connect, as a section of a list. Used for the first connection and to
/// replace either later. The saved key is never shown.
struct MuseAddressForm: View {
    @Environment(MuseConnector.self) private var museConnector: MuseConnector?

    @Binding var entry: MuseAddressEntry
    /// Whether an inbox is being tried, also from an earlier time this form was open.
    let isConnecting: Bool
    let title: LocalizedStringKey
    let explanation: LocalizedStringKey
    var connected: () -> Void = {}

    var body: some View {
        let isBusy = isConnecting || entry.isConnecting
        Section {
            MuseAddressRow(title: "Address", problem: problem(for: .address)) {
                TextField("Address", text: $entry.address, prompt: Text(verbatim: "https://…"))
                    .keyboardType(.URL)
                    .textContentType(.URL)
            }
            .disabled(isBusy)
            MuseAddressRow(title: "Key", problem: problem(for: .key)) {
                SecureField("Key", text: $entry.key, prompt: Text("Paste your app key"))
                    // Not a password: otherwise iOS may offer to save it as one for a website.
                    .textContentType(.oneTimeCode)
            }
            .disabled(isBusy)
        } header: {
            Text(title)
                .foregroundStyle(Theme.secondaryText)
        }
        .cardRows()

        Section {
            Button(action: connect) {
                HStack(spacing: 10) {
                    if isBusy { ProgressView() }
                    Text(isBusy ? "Connecting…" : "Connect")
                        .font(.headline)
                }
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(canConnect ? Theme.onAccent : Theme.secondaryText)
                .background(canConnect ? Theme.accent : Theme.surface, in: .rect(cornerRadius: 16))
            }
            .buttonStyle(.plain)
            .disabled(!canConnect)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                if let problem = entry.problem, problem.field == nil {
                    Text(problem.text)
                        .foregroundStyle(Theme.softRed)
                }
                Text(explanation)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
    }

    private var canConnect: Bool {
        entry.isComplete && !isConnecting && !entry.isConnecting
    }

    private func problem(for field: ConnectProblem.Field) -> String? {
        entry.problem?.field == field ? entry.problem?.text : nil
    }

    private func connect() {
        guard canConnect, let museConnector else { return }
        entry.problem = nil
        let address: InboxAddress
        do {
            address = try InboxAddress(address: entry.address, key: entry.key)
        } catch {
            entry.problem = ConnectProblem(error)
            return
        }
        entry.isConnecting = true
        // Goes on if the sheet is closed meanwhile.
        Task {
            let problem = await museConnector.connect(address)
            entry.isConnecting = false
            if let problem {
                entry.problem = ConnectProblem(problem)
            } else {
                entry.key = ""
                connected()
            }
        }
    }
}
