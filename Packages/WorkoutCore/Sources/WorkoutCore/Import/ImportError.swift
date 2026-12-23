import Foundation

/// A problem found while reading pasted or picked import text, worded for the person who pasted it.
/// It points at the line when one could be found, and at the field name otherwise. Muse often sends a whole
/// file on one line, so it also says how far along that line and quotes the text there.
public struct ImportError: Error, Equatable, CustomStringConvertible {
    /// The field path, like `planDays[0].exercises[2].targetSets`, when known.
    public let field: String?
    /// The 1-based line in the pasted text, when it could be located.
    public let line: Int?
    /// What is wrong, in plain words.
    public let reason: String

    /// The 1-based position on that line of the pasted text, counted in characters.
    public let column: Int?
    /// A short quote of the pasted line around that position.
    public let near: String?

    public init(field: String?, line: Int?, reason: String, column: Int? = nil, near: String? = nil) {
        self.field = field
        self.line = line
        self.reason = reason
        self.column = column
        self.near = near
    }

    /// `Line 1, character 250, planDays[0].name: reason Near: "…"`, leaving out the parts that are unknown.
    public var description: String {
        var location: [String] = []
        if let line { location.append("Line \(line)") }
        if let column { location.append("character \(column)") }
        if let field { location.append(field) }
        var text = location.isEmpty ? reason : "\(location.joined(separator: ", ")): \(reason)"
        if let near {
            // Ends the reason's sentence, so the quote doesn't run on from it.
            if let last = text.last, !".!?".contains(last) { text += "." }
            text += " Near: \"\(near)\""
        }
        return text
    }
}
