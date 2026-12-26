import SwiftUI
import WorkoutCore

/// "Address and key" on the Muse sheet: shows the address, and replaces it or the key.
struct MuseAddressView: View {
    @Environment(\.dismiss) private var dismiss

    let isConnecting: Bool
    @State private var entry: MuseAddressEntry

    init(inboxURL: URL?, isConnecting: Bool) {
        self.isConnecting = isConnecting
        _entry = State(initialValue: MuseAddressEntry(address: inboxURL?.absoluteString ?? ""))
    }

    var body: some View {
        List {
            MuseAddressForm(
                entry: $entry, isConnecting: isConnecting, title: "Your inbox",
                explanation: "The saved key is never shown. To change the address or the key, paste your app key here. The connection you have stays until the new one works.",
                connected: dismiss.callAsFunction)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Address and key")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { entry.key = "" }
    }
}
