import Foundation

/// A file written by Muse, once we know whether it is a plan or a workout history.
public enum ImportFile: Sendable {
    case plan(PlanFile)
    case history(HistoryFile)

    /// The only file format version this app reads.
    static let supportedVersion = 1

    /// Reads pasted text: finds the JSON, checks it is valid, tells a plan from a history,
    /// checks the format version and decodes it. Every problem comes back as an `ImportError`
    /// that names the field and the place in the pasted text where it can be found.
    public static func read(text: String) throws(ImportError) -> (file: ImportFile, source: ImportSource) {
        guard let extracted = ImportText.extractJSON(from: text) else { throw notMuseFile }
        let source = ImportSource(
            json: extracted.json, lineOffset: extracted.lineOffset,
            linePrefix: extracted.linePrefix, lineSuffix: extracted.lineSuffix)
        return (try read(source), source)
    }

    /// Reads JSON that has nothing around it, with the same checks as pasted text.
    static func read(_ source: ImportSource) throws(ImportError) -> ImportFile {
        let data = Data(source.json.utf8)

        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data)
        } catch {
            // `NSJSONSerializationErrorIndex` is the byte where parsing stopped. The decoder's own
            // "around line N" text is less reliable (it can be a line off), so the index is used.
            let index = (error as NSError).userInfo["NSJSONSerializationErrorIndex"] as? Int ?? source.json.utf8.count
            throw source.error(
                atOffset: index,
                reason: "This isn't valid JSON. Check for a missing comma, quote or bracket here.")
        }
        guard let top = object as? [String: Any] else { throw notMuseFile }

        let isPlan = top["planDays"] != nil
        let isHistory = top["workouts"] != nil
        if isPlan && isHistory {
            throw ImportError(
                field: nil, line: nil,
                reason: "This file has both planDays and workouts. Import a plan or a history, one at a time.")
        }
        guard isPlan || isHistory else { throw notMuseFile }

        if let number = versionNumber(top["version"]), number != Double(supportedVersion) {
            let version = Int(exactly: number).map(String.init) ?? String(number)
            throw source.error(
                field: "version",
                reason: "This file uses format version \(version); this app reads version \(supportedVersion).")
        }

        do {
            return isPlan ? .plan(try PlanFile.decode(from: data)) : .history(try HistoryFile.decode(from: data))
        } catch let PlanImportError.invalidFile(field, reason) {
            throw source.error(field: field, reason: reason)
        } catch {
            throw source.error(field: nil, reason: error.localizedDescription)
        }
    }

    /// Reads a picked file's bytes, which must be UTF-8 text.
    public static func read(data: Data) throws(ImportError) -> (file: ImportFile, source: ImportSource) {
        guard let text = String(data: data, encoding: .utf8) else {
            throw ImportError(field: nil, line: nil, reason: "The file isn't text")
        }
        return try read(text: text)
    }

    /// `2`, `2.0` and `"2"` all read as 2, so a newer file is reported as such however it writes its version.
    /// Anything that isn't a number is nil and is left to the decoder to reject.
    private static func versionNumber(_ value: Any?) -> Double? {
        let number = (value as? Double) ?? (value as? String).flatMap { Double(NameKey.trimmed($0)) }
        return number.flatMap { $0.isFinite ? $0 : nil }
    }

    private static var notMuseFile: ImportError {
        ImportError(field: nil, line: nil, reason: "This doesn't look like a Muse file")
    }
}
