import Foundation

/// What the Backup screen says.
public struct BackupStatus: Equatable, Sendable {
    public enum Upload: Equatable, Sendable {
        case uploaded, waiting(reason: String?)

        /// Stands next to "In iCloud".
        public var text: String {
            switch self {
            case .uploaded: "Yes"
            case .waiting: "Waiting"
            }
        }
    }

    public struct Problem: Equatable, Sendable {
        public var title: String
        public var advice: String
    }

    /// Nil: not set up.
    public var folderName: String?
    /// "Today, 7:42 pm", or "Not yet".
    public var lastBackup: String
    /// Nil without a backup, and while the folder can't be looked at: then nobody knows.
    public var upload: Upload?
    public var problem: Problem?
    /// Whether choosing a folder solves the problem.
    public var offersFolder: Bool

    /// `folderName`, `last` and `problem` are `BackupMemory`'s. As in `MuseText`, `now` has no default.
    public init(
        folderName: String?, last: LastBackup?, problem: BackupProblem?, isLowPower: Bool, isOnline: Bool,
        now: Date, calendar: Calendar = .current, locale: Locale = .current
    ) {
        self.folderName = folderName
        lastBackup = last.map { MuseText.moment($0.date, now: now, calendar: calendar, locale: locale) } ?? "Not yet"
        upload = if let last, problem?.isAboutTheFolder != true {
            last.upload == .uploaded
                ? .uploaded : .waiting(reason: isLowPower ? "Low Power Mode is on" : isOnline ? nil : "No internet")
        } else {
            nil
        }
        self.problem = problem.map {
            Problem(title: Self.title(last: last, now: now, calendar: calendar, locale: locale), advice: $0.advice)
        }
        offersFolder = switch problem {
        case .folderMissing, .accessWithdrawn, .notInICloudDrive: true
        default: false
        }
    }

    private static func title(last: LastBackup?, now: Date, calendar: Calendar, locale: Locale) -> String {
        guard let last else { return "No backup yet" }
        let day = MuseText.day(last.date, now: now, calendar: calendar, locale: locale)
        // In the middle of a sentence. A month keeps its capital.
        return "No backup since \(["Today", "Yesterday"].contains(day) ? day.lowercased() : day)"
    }
}

extension BackupProblem {
    /// What is wrong and what to do about it.
    var advice: String {
        switch self {
        case .folderMissing: "The folder can't be found. Choose it again."
        case .accessWithdrawn: "The app may not open the folder any more. Choose it again."
        case .notInICloudDrive: "Choose a folder in iCloud Drive. One on the iPhone would be lost with it."
        case .iCloudOff: "iCloud Drive is off. Turn it on in Settings, under your name."
        case .iCloudFull: "Your iCloud storage is full. The backup is only on this iPhone."
        case .phoneFull: "The iPhone has no space left."
        case .proofFailed: "The backup didn't match your data. The app will try again."
        case .offline, .other: "Something went wrong. The app will try again."
        }
    }

    /// Why a folder the user just picked isn't taken. Unlike a backup, the app doesn't try that again by itself.
    public var refusal: String {
        switch self {
        case .offline, .other: "The folder couldn't be used. Choose it again, or another one."
        default: advice
        }
    }
}

/// The one line about backups on the Plan tab.
public enum BackupNotice: Equatable, Sendable {
    case stopped, notReachingICloud

    /// How long it may go wrong before the user is told.
    private static let patience: TimeInterval = 3 * 24 * 3600

    /// The dates are `BackupMemory`'s. Nil while there is nothing to worry about.
    public init?(failingSince: Date?, waitingSince: Date?, noFolderSince: Date?, now: Date) {
        func isLong(_ since: Date?) -> Bool {
            since.map { now.timeIntervalSince($0) >= Self.patience } ?? false
        }
        if isLong(failingSince) || isLong(noFolderSince) {
            self = .stopped
        } else if isLong(waitingSince) {
            self = .notReachingICloud
        } else {
            return nil
        }
    }

    public var text: String {
        switch self {
        case .stopped: "Backups have stopped"
        case .notReachingICloud: "Backups aren't reaching iCloud"
        }
    }

    /// What tapping the line does.
    public var action: String {
        switch self {
        case .stopped: "Fix"
        case .notReachingICloud: "See"
        }
    }
}
