import SwiftUI
import WorkoutCore

/// The connected inbox on the Muse sheet: the switch, when it was last up to date, what is wrong, and the way to
/// its address and key.
struct MuseConnectionSection: View {
    let status: MuseStatus
    let setOn: (Bool) -> Void

    var body: some View {
        Section {
            Toggle("Share with Muse", isOn: Binding(get: { status.state == .on }, set: { setOn($0) }))
                // The app's lime would hide the white knob.
                .tint(.green)
                .disabled(status.isConnecting)
            if let problem {
                VStack(alignment: .leading, spacing: 2) {
                    Text(problem.title)
                        .foregroundStyle(Theme.softRed)
                    Text(problem.advice)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
            LabeledContent("Last sent", value: status.lastSentAt.map { MuseText.moment($0, now: .now) } ?? "Not yet")
            NavigationLink("Address and key", value: MuseRoute.address)
        }
        .listRowBackground(Theme.surface)
    }

    private var problem: (title: String, advice: LocalizedStringKey)? {
        switch status.sendingProblem {
        case .keyRefused:
            ("The inbox refused the key", "Replace it under Address and key.")
        case .notSent(let since):
            (MuseText.nothingSent(since: since, now: .now), "The app keeps trying while it is open.")
        // Only while connecting, where the form shows it.
        case .addressNotSaved, nil:
            nil
        }
    }
}
