import Foundation

/// Finds where in a JSON text a field or byte offset is, so errors can say "Line 12".
enum JSONLineLocator {
    /// One step of a field path: an object key or an array index.
    private enum Step: Equatable {
        case key(String)
        case index(Int)
    }

    /// One open `{` or `[` while scanning.
    private struct Container {
        var isObject: Bool
        var key = ""             // objects: the member we are inside
        var expectingKey = true  // objects: the next string is a key
        var index = 0            // arrays: the element we are inside
        var elementSeen = false  // arrays: this element has already started
    }

    /// The 1-based line where `field` (written like `planDays[0].exercises[2].targetSets`) starts:
    /// the line of the key for an object member, or of the first character for an array element.
    /// `(root)` is line 1. Returns nil when the path is not in the text.
    static func line(ofField field: String, in json: String) -> Int? {
        position(ofField: field, in: json)?.line
    }

    /// Like `line(ofField:in:)`, also giving the byte in `json` where the key or element starts.
    static func position(ofField field: String, in json: String) -> (line: Int, utf8Offset: Int)? {
        guard let target = steps(of: field) else { return nil }
        if target.isEmpty { return (1, 0) }

        let bytes = Array(json.utf8)
        var stack: [Container] = []
        var line = 1
        var i = 0

        /// True when the containers currently open spell out the target path.
        func atTarget() -> Bool {
            guard stack.count == target.count else { return false }
            for (container, step) in zip(stack, target) {
                let here: Step = container.isObject ? .key(container.key) : .index(container.index)
                if here != step { return false }
            }
            return true
        }

        /// Called at the first character of a value: array elements are matched here.
        func startValue() -> Bool {
            guard let top = stack.indices.last, !stack[top].isObject, !stack[top].elementSeen else { return false }
            stack[top].elementSeen = true
            return atTarget()
        }

        while i < bytes.count {
            let byte = bytes[i]
            switch byte {
            case 0x0A:
                line += 1
            case 0x20, 0x09, 0x0D:
                break
            case UInt8(ascii: "\""):
                let startLine = line
                let startOffset = i
                let isKey = stack.last.map { $0.isObject && $0.expectingKey } ?? false
                if !isKey, startValue() { return (startLine, startOffset) }
                var content: [UInt8] = []
                i += 1
                while i < bytes.count, bytes[i] != UInt8(ascii: "\"") {
                    if bytes[i] == UInt8(ascii: "\\"), i + 1 < bytes.count {
                        i += 1
                    }
                    if bytes[i] == 0x0A { line += 1 }
                    content.append(bytes[i])
                    i += 1
                }
                if isKey {
                    stack[stack.count - 1].key = String(decoding: content, as: UTF8.self)
                    stack[stack.count - 1].expectingKey = false
                    if atTarget() { return (startLine, startOffset) }
                }
            case UInt8(ascii: "{"), UInt8(ascii: "["):
                if startValue() { return (line, i) }
                stack.append(Container(isObject: byte == UInt8(ascii: "{")))
            case UInt8(ascii: "}"), UInt8(ascii: "]"):
                _ = stack.popLast()
            case UInt8(ascii: ","):
                if let top = stack.indices.last {
                    if stack[top].isObject {
                        stack[top].expectingKey = true
                    } else {
                        stack[top].index += 1
                        stack[top].elementSeen = false
                    }
                }
            case UInt8(ascii: ":"):
                break
            default:
                // A number, true, false or null: only matters as the start of an array element.
                if startValue() { return (line, i) }
            }
            i += 1
        }
        return nil
    }

    /// The 1-based line that contains the byte at `utf8Offset`. Offsets past the end give the last line.
    static func line(atOffset utf8Offset: Int, in json: String) -> Int {
        let bytes = json.utf8
        let end = min(max(utf8Offset, 0), bytes.count)
        return bytes.prefix(end).reduce(1) { $1 == 0x0A ? $0 + 1 : $0 }
    }

    /// Splits `planDays[0].name` into `.key("planDays"), .index(0), .key("name")`.
    /// `(root)` and the empty string give no steps. Returns nil for a path it can't read.
    private static func steps(of field: String) -> [Step]? {
        if field == "(root)" || field.isEmpty { return [] }
        var result: [Step] = []
        var key = ""
        var chars = field[...]
        func flushKey() {
            if !key.isEmpty { result.append(.key(key)) }
            key = ""
        }
        while let char = chars.popFirst() {
            switch char {
            case ".":
                flushKey()
            case "[":
                flushKey()
                var digits = ""
                while let next = chars.popFirst(), next != "]" { digits.append(next) }
                guard let index = Int(digits) else { return nil }
                result.append(.index(index))
            default:
                key.append(char)
            }
        }
        flushKey()
        return result
    }
}
