import WorkoutCore

/// What is typed in `MuseAddressForm`. Whoever holds it clears the key when the form goes.
struct MuseAddressEntry {
    var address = ""
    var key = ""
    /// Why the last try didn't work.
    var problem: ConnectProblem?
    /// True from the tap on Connect until its outcome is known.
    var isConnecting = false

    var isComplete: Bool {
        !address.allSatisfy(\.isWhitespace) && !key.allSatisfy(\.isWhitespace)
    }
}
