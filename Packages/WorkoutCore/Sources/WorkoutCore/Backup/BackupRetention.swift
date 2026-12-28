import Foundation

/// Which old backups may be removed. It decides what of the user's gets deleted, so in doubt a file stays.
enum BackupRetention {
    static let kept = 30

    /// The file names that may go, newest first. Only files this installation wrote (`install`) and that have
    /// reached iCloud are looked at, and only they count towards the 30. Of those, the ones after the 30th may
    /// go, and so may a backup of `.changes` in `replaceable` once there is a newer one.
    ///
    /// Nothing goes unless `last`, the backup just made, is known and no file of this installation is dated
    /// after it, whether that file is in iCloud or not. A later date means the phone's clock was wrong, and
    /// then the dates don't say which file holds the newest data: an old one could push out, or "replace", the
    /// only up-to-date copy in iCloud. The accepted cost: after a clock was once set forward, files pile up
    /// past 30 until the real date has passed theirs.
    ///
    /// Two always stay: `last`, and the newest of those with the most workouts, so that a loss of data can't
    /// push the full history out.
    static func removable(
        _ files: [StoredFile], install: String, last: String?, replaceable: Set<String>
    ) -> [String] {
        let mine = files.compactMap { file -> (file: StoredFile, name: BackupName)? in
            guard let name = BackupName(fileName: file.fileName), name.install == install else { return nil }
            return (file, name)
        }
        // Dates read from names are whole seconds.
        guard let lastDate = last.flatMap(BackupName.init(fileName:))?.date,
              mine.allSatisfy({ $0.name.date <= lastDate })
        else { return [] }

        let uploaded = mine
            .filter { $0.file.upload == .uploaded }
            // The file name settles the order of two made in the same second.
            .sorted { ($0.name.date, $0.file.fileName) > ($1.name.date, $1.file.fileName) }
        guard let newest = uploaded.first, let most = uploaded.map(\.name.workouts).max() else { return [] }
        let fullest = uploaded.first { $0.name.workouts == most }?.file.fileName

        return uploaded.enumerated().compactMap { index, entry in
            let fileName = entry.file.fileName
            let replaced = entry.name.kind == .changes && replaceable.contains(fileName)
                && entry.name.date < newest.name.date
            guard index >= kept || replaced, fileName != last, fileName != fullest else { return nil }
            return fileName
        }
    }
}
