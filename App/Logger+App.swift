import OSLog

extension Logger {
    static let seeding = Logger(subsystem: "io.github.kartikeya0611.workout", category: "seeding")
    static let workout = Logger(subsystem: "io.github.kartikeya0611.workout", category: "workout")
    /// Never the key, the address, or what a plan or workout says.
    static let muse = Logger(subsystem: "io.github.kartikeya0611.workout", category: "muse")
}
