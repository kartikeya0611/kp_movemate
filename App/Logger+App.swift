import OSLog

extension Logger {
    static let seeding = Logger(subsystem: "io.github.kartikeya0611.workout", category: "seeding")
    static let workout = Logger(subsystem: "io.github.kartikeya0611.workout", category: "workout")
    /// Never the key, the address, or what a plan or workout says.
    static let muse = Logger(subsystem: "io.github.kartikeya0611.workout", category: "muse")
    /// Never a path, a file name, or what is in a backup. `BackupRunner` and the folder log here too. The controller
    /// uses `notice`, which iOS keeps for a while, so that a backup made behind a locked phone can be looked up.
    static let backup = Logger(subsystem: "io.github.kartikeya0611.workout", category: "backup")
}
