import Foundation

/// The JSON text an import was read from, and where it sat in the pasted text.
/// Later checks use it to turn "this field is wrong" into an error that says which line to look at.
public struct ImportSource: Sendable {
    /// The JSON alone, with any chat text or code fence removed.
    public let json: String
    /// How many lines of the pasted text come before the first line of `json`.
    public let lineOffset: Int

    public init(json: String, lineOffset: Int) {
        self.json = json
        self.lineOffset = lineOffset
    }

    /// An error for `field` (like `planDays[0].name`) with its line in the pasted text.
    ///
    /// When the field itself isn't in the text (a missing key), the line of the closest part of it that is
    /// there is used, so the person is still pointed at the right object. Passing a nil field gives an error without a line.
    public func error(field: String?, reason: String) -> ImportError {
        ImportError(field: field, line: field.flatMap(pastedLine(ofField:)), reason: reason)
    }

    /// An error at a byte position in `json` (used for JSON syntax errors).
    func error(atOffset utf8Offset: Int, reason: String) -> ImportError {
        let line = JSONLineLocator.line(atOffset: utf8Offset, in: json) + lineOffset
        return ImportError(field: nil, line: line, reason: reason)
    }

    /// The pasted-text line of `field`, trying shorter and shorter parents until one is found,
    /// and the first line of the JSON when none is.
    private func pastedLine(ofField field: String) -> Int? {
        var path = field
        while true {
            if let line = JSONLineLocator.line(ofField: path, in: json) { return line + lineOffset }
            // Nothing left to shorten: point at the start of the JSON (right for a missing top-level key).
            guard let cut = path.lastIndex(where: { $0 == "." || $0 == "[" }) else { return 1 + lineOffset }
            path = String(path[..<cut])
        }
    }
}
