import Foundation

/// Which old backups may be removed. It decides what of the user's gets deleted, so in doubt a file stays.
enum BackupRetention {
    static let kept = 30

    /// The file names that may go, newest first. Only files this installation wrote (`install`) and that have
    /// reached iCloud are looked at, and only they count towards the 30. Of those, the ones after the 30th may
    /// go, and so may one in `replaceable` once there is a newer one.
    ///
    /// Two always stay: `last`, the backup just made, which looks old if the phone's clock was set back, and
    /// the newest of those with the most workouts, so that a loss of data can't push the full history out.
    static func removable(
        _ files: [StoredFile], install: String, last: String?, replaceable: Set<String>
    ) -> [String] {
        let own = files
            .compactMap { file -> (fileName: String, name: BackupName)? in
                guard file.upload == .uploaded, let name = BackupName(fileName: file.fileName),
                      name.install == install
                else { return nil }
                return (file.fileName, name)
            }
            // The file name settles the order of two made in the same second.
            .sorted { ($0.name.date, $0.fileName) > ($1.name.date, $1.fileName) }
        guard let newest = own.first, let most = own.map(\.name.workouts).max() else { return [] }
        let fullest = own.first { $0.name.workouts == most }?.fileName

        return own.enumerated().compactMap { index, file in
            let replaced = replaceable.contains(file.fileName) && file.name.date < newest.name.date
            guard index >= kept || replaced, file.fileName != last, file.fileName != fullest else { return nil }
            return file.fileName
        }
    }
}
