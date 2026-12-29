import Foundation

/// Why a backup was made.
public enum BackupKind: String, Codable, Sendable {
    case finished, changes, manual
}

/// What a backup's file name says, so that the files can be listed and thinned out without downloading them:
///
///     Workout backup 2026-12-28 14.10.05Z - 48 workouts - finished - 3f9a2c1b.json
///
/// The date is UTC in whole seconds, and the last part is the mark of the installation that wrote the file.
/// "workouts" stays plural for one workout too.
public struct BackupName: Equatable, Sendable {
    public var date: Date
    public var workouts: Int
    public var kind: BackupKind
    public var install: String

    public var fileName: String {
        // Cut down to the second first, so that a fraction can never round the name up.
        let whole = Date(timeIntervalSinceReferenceDate: date.timeIntervalSinceReferenceDate.rounded(.down))
        let time = BackupDate.text(whole).replacing("T", with: " ").replacing(":", with: ".")
        return "Workout backup \(time) - \(workouts) workouts - \(kind.rawValue) - \(install).json"
    }
}

extension BackupName {
    /// Nil for any name the app wouldn't write itself, such as a copy ("… 2.json") or a renamed file. Such a
    /// file is the user's, and is never removed.
    public init?(fileName: String) {
        let parts = fileName.split(separator: " - ", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        let time = String(parts[0].dropFirst("Workout backup ".count))
        let install = String(parts[3].dropLast(".json".count))
        guard let date = BackupDate.date(time.replacing(" ", with: "T").replacing(".", with: ":")),
              let workouts = Int(parts[1].prefix { $0 != " " }), workouts >= 0,
              let kind = BackupKind(rawValue: String(parts[2])),
              install.count == 8, install.allSatisfy({ "0123456789abcdef".contains($0) })
        else { return nil }
        self.init(date: date, workouts: workouts, kind: kind, install: install)
        // Written again and compared, which settles the fixed words and every other spelling.
        guard self.fileName == fileName else { return nil }
    }
}
