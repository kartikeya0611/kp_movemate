import Foundation

/// Why a plan file could not be imported. The message names the field, so it can be shown to the user.
public enum PlanImportError: Error, Equatable, CustomStringConvertible {
    case invalidFile(field: String, reason: String)
    case unknownExercise(name: String, day: String)

    public var description: String {
        switch self {
        case let .invalidFile(field, reason):
            "\(field): \(reason)"
        case let .unknownExercise(name, day):
            "Exercise '\(name)' in day '\(day)' isn't in the exercises list"
        }
    }

    init(_ error: DecodingError) {
        switch error {
        case let .typeMismatch(type, context):
            self = .invalidFile(field: Self.path(context.codingPath), reason: Self.expected(type))
        case let .valueNotFound(_, context):
            self = .invalidFile(field: Self.path(context.codingPath), reason: "missing value")
        case let .keyNotFound(key, context):
            self = .invalidFile(field: Self.path(context.codingPath + [key]), reason: "required field is missing")
        case let .dataCorrupted(context):
            self = .invalidFile(field: Self.path(context.codingPath), reason: context.debugDescription)
        @unknown default:
            self = .invalidFile(field: "(root)", reason: String(describing: error))
        }
    }

    /// What a value should have been, in words for the person who pasted the file rather than Swift type names.
    private static func expected(_ type: Any.Type) -> String {
        let name = String(describing: type)
        return switch name {
        case "Int": "expected a whole number"
        case "Double": "expected a number"
        case "String": "expected text"
        case "Bool": "expected true or false"
        default:
            if name.hasPrefix("Array<") {
                "expected a list"
            } else if name.hasPrefix("Dictionary<") {
                "expected a group of fields in { }"
            } else {
                "has the wrong kind of value"
            }
        }
    }

    /// Joins a coding path as `planDays[0].sortOrder`.
    static func path(_ codingPath: [any CodingKey]) -> String {
        var result = ""
        for key in codingPath {
            if let index = key.intValue {
                result += "[\(index)]"
            } else {
                result += result.isEmpty ? key.stringValue : ".\(key.stringValue)"
            }
        }
        return result.isEmpty ? "(root)" : result
    }
}
