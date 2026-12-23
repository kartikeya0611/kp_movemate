import Foundation

/// Cleans up text pasted from a chat so only the JSON is left.
public enum ImportText {
    /// Finds the JSON inside pasted text.
    ///
    /// If the text has a ``` code fence, the contents of the first fence that holds a `{` are used.
    /// Otherwise everything from the first `{` to the last `}` is used (to the end of the text if there is
    /// no closing brace, so a cut-off paste still gets a located error).
    /// `lineOffset` is how many lines come before the JSON, so line numbers can be mapped back to the paste.
    /// `linePrefix` and `lineSuffix` are what shares a line with the start and end of the JSON.
    /// Returns nil when the text has no `{` at all.
    public static func extractJSON(
        from text: String
    ) -> (json: String, lineOffset: Int, linePrefix: String, lineSuffix: String)? {
        guard text.contains("{") else { return nil }
        let candidate = fencedContents(in: text) ?? bracedSlice(of: text)
        guard let candidate else { return nil }
        return trimmed(candidate, in: text)
    }

    /// The text between the first pair of ``` fences that contains a `{`.
    private static func fencedContents(in text: String) -> Substring? {
        var searchStart = text.startIndex
        while let open = text.range(of: "```", range: searchStart..<text.endIndex) {
            // The opening fence line may carry a language tag like "json"; skip to the end of that line.
            // `isNewline` also matches a Windows "\r\n", which Swift treats as one Character that is not "\n".
            guard let lineEnd = text[open.upperBound...].firstIndex(where: \.isNewline) else { return nil }
            let contentStart = text.index(after: lineEnd)
            let close = text.range(of: "```", range: contentStart..<text.endIndex)
            let contents = text[contentStart..<(close?.lowerBound ?? text.endIndex)]
            if contents.contains("{") { return contents }
            guard let close else { return nil }
            searchStart = close.upperBound
        }
        return nil
    }

    /// From the first `{` to the last `}` (or the end of the text when there is no `}` after it).
    private static func bracedSlice(of text: String) -> Substring? {
        guard let first = text.firstIndex(of: "{") else { return nil }
        let end = text[first...].lastIndex(of: "}").map { text.index(after: $0) } ?? text.endIndex
        return text[first..<end]
    }

    /// Trims whitespace around the slice and counts the lines before where it now starts.
    private static func trimmed(
        _ slice: Substring, in text: String
    ) -> (json: String, lineOffset: Int, linePrefix: String, lineSuffix: String)? {
        let whitespace = CharacterSet.whitespacesAndNewlines
        var start = slice.startIndex
        var end = slice.endIndex
        while start < end, text[start].unicodeScalars.allSatisfy(whitespace.contains) {
            start = text.index(after: start)
        }
        while end > start {
            let previous = text.index(before: end)
            guard text[previous].unicodeScalars.allSatisfy(whitespace.contains) else { break }
            end = previous
        }
        guard start < end else { return nil }
        let lineOffset = text[text.startIndex..<start].utf8.reduce(0) { $1 == 0x0A ? $0 + 1 : $0 }
        // `isNewline` also stops at a "\r\n".
        let before = text[..<start]
        let linePrefix = before[(before.lastIndex(where: \.isNewline).map(text.index(after:)) ?? text.startIndex)...]
        let lineSuffix = text[end...].prefix { !$0.isNewline }
        return (String(text[start..<end]), lineOffset, String(linePrefix), String(lineSuffix))
    }
}
