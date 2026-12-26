import SwiftUI
import WorkoutCore

/// "Address and key" on the Muse sheet: shows the address, and replaces it or the key.
struct MuseAddressView: View {
    @Environment(\.dismiss) private var dismiss

    let isConnecting: Bool
    /// Connecting turns sharing on again, so the screen says so.
    let isSharingOff: Bool
    @State private var entry: MuseAddressEntry

    init(inboxURL: URL?, isConnecting: Bool, isSharingOff: Bool) {
        self.isConnecting = isConnecting
        self.isSharingOff = isSharingOff
        _entry = State(initialValue: MuseAddressEntry(address: inboxURL?.absoluteString ?? ""))
    }

    var body: some View {
        List {
            MuseAddressForm(
                entry: $entry, isConnecting: isConnecting, title: "Your inbox",
                explanation: explanation,
                connected: dismiss.callAsFunction)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Address and key")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { entry.key = "" }
    }

    private var explanation: LocalizedStringKey {
        isSharingOff
            ? "The saved key is never shown. To change the address or the key, paste your app key here. The connection you have stays until the new one works. Connecting turns sharing on."
            : "The saved key is never shown. To change the address or the key, paste your app key here. The connection you have stays until the new one works."
    }
}
