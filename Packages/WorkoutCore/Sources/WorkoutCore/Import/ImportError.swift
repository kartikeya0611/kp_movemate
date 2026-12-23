import Foundation

/// A problem found while reading pasted or picked import text, worded for the person who pasted it.
/// It points at the line when one could be found, and at the field name otherwise.
public struct ImportError: Error, Equatable, CustomStringConvertible {
    /// The field path, like `planDays[0].exercises[2].targetSets`, when known.
    public let field: String?
    /// The 1-based line in the pasted text, when it could be located.
    public let line: Int?
    /// What is wrong, in plain words.
    public let reason: String

    public init(field: String?, line: Int?, reason: String) {
        self.field = field
        self.line = line
        self.reason = reason
    }

    /// `Line 12, planDays[0].name: reason`, leaving out the parts that are unknown.
    public var description: String {
        var location: [String] = []
        if let line { location.append("Line \(line)") }
        if let field { location.append(field) }
        guard !location.isEmpty else { return reason }
        return "\(location.joined(separator: ", ")): \(reason)"
    }
}
