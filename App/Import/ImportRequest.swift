import Foundation

/// Asks the app to show the Import sheet. `data` is a file to read straight away
/// (nil opens the sheet on its start screen, with Paste and Choose File).
struct ImportRequest: Identifiable {
    let id = UUID()
    var data: Data?
}
