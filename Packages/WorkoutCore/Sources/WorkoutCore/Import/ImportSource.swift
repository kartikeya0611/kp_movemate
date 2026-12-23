import Foundation

/// The JSON text an import was read from, and where it sat in the pasted text.
/// Later checks use it to turn "this field is wrong" into an error that says which line to look at.
public struct ImportSource: Sendable {
    /// The JSON alone, with any chat text or code fence removed.
    public let json: String
    /// How many lines of the pasted text come before the first line of `json`.
    public let lineOffset: Int

    /// Pasted text on the same line as the first line of `json`, before it (chat like `Here you go: `).
    let linePrefix: String
    /// Pasted text on the same line as the last line of `json`, after it.
    let lineSuffix: String

    public init(json: String, lineOffset: Int, linePrefix: String = "", lineSuffix: String = "") {
        self.json = json
        self.lineOffset = lineOffset
        self.linePrefix = linePrefix
        self.lineSuffix = lineSuffix
    }

    /// An error for `field` (like `planDays[0].name`) with its place in the pasted text.
    ///
    /// When the field itself isn't in the text (a missing key), the place of the closest part of it that is
    /// there is used, so the person is still pointed at the right object. Passing a nil field gives an error without a place.
    public func error(field: String?, reason: String) -> ImportError {
        guard let field else { return ImportError(field: nil, line: nil, reason: reason) }
        return error(field: field, atOffset: offset(ofField: field), reason: reason)
    }

    /// An error at a byte position in `json` (used for JSON syntax errors).
    func error(atOffset utf8Offset: Int, reason: String) -> ImportError {
        error(field: nil, atOffset: utf8Offset, reason: reason)
    }

    private func error(field: String?, atOffset utf8Offset: Int, reason: String) -> ImportError {
        let line = JSONLineLocator.line(atOffset: utf8Offset, in: json)
        let place = place(atOffset: utf8Offset, onLine: line)
        return ImportError(
            field: field, line: line + lineOffset, reason: reason, column: place.column, near: place.near)
    }

    /// The byte where `field` starts, trying shorter and shorter parents until one is found,
    /// and the start of the JSON when none is (right for a missing top-level key).
    private func offset(ofField field: String) -> Int {
        var path = field
        while true {
            if let position = JSONLineLocator.position(ofField: path, in: json) { return position.utf8Offset }
            guard let cut = path.lastIndex(where: { $0 == "." || $0 == "[" }) else { return 0 }
            path = String(path[..<cut])
        }
    }

    /// The character number and nearby text for a byte of `json`, as they are on the pasted line.
    private func place(atOffset utf8Offset: Int, onLine line: Int) -> (column: Int, near: String) {
        // Split by byte, not by Character: a Windows "\r\n" is a single Character in Swift.
        let bytes = Array(json.utf8)
        let offset = min(max(utf8Offset, 0), bytes.count)
        let start = bytes[..<offset].lastIndex(of: 0x0A).map { $0 + 1 } ?? 0
        let end = bytes[offset...].firstIndex(of: 0x0A) ?? bytes.count
        let prefix = line == 1 ? linePrefix : ""
        let suffix = end == bytes.count ? lineSuffix : ""
        var text = prefix + String(decoding: bytes[start..<end], as: UTF8.self) + suffix
        if text.last == "\r" { text.removeLast() }

        // Count the characters that end at or before the byte, so emoji and accents count once.
        let target = prefix.utf8.count + offset - start
        var seen = 0
        var index = 0
        for character in text {
            seen += character.utf8.count
            if seen > target { break }
            index += 1
        }
        return (index + 1, Self.excerpt(of: text, around: index))
    }

    /// About 20 characters each side of `index`, with "…" where the line goes on.
    private static func excerpt(of line: String, around index: Int) -> String {
        let characters = Array(line)
        let lower = max(index - 20, 0)
        let upper = min(index + 20, characters.count)
        let quote = String(characters[lower..<upper].map { $0.isNewline || $0 == "\t" ? " " : $0 })
        return (lower > 0 ? "…" : "") + quote + (upper < characters.count ? "…" : "")
    }
}
