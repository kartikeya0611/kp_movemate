import Foundation

/// How names are matched across files and the store: ignoring case and surrounding spaces.
enum NameKey {
    static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    static func trimmed(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// How workout titles are compared: like `key`, and also ignoring extra spaces inside the title and the
    /// difference between `-`, `–` and `—`, because a title retyped by Muse can come back slightly different.
    static func looseTitle(_ title: String) -> String {
        let dashed = title.replacingOccurrences(of: "\u{2013}", with: "-").replacingOccurrences(of: "\u{2014}", with: "-")
        return dashed.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }
}
