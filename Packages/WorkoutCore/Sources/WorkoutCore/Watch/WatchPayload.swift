import Foundation
import OSLog

/// How the phone and the Watch wrap what they send each other: JSON under one key, in the kind of dictionary
/// Watch Connectivity carries. Messages, replies, application context and user info all look the same.
public enum WatchPayload {
    public static let key = "payload"
    private static let logger = Logger(subsystem: "io.github.kartikeya0611.workout", category: "watch")

    public static func encode(_ snapshot: WorkoutSnapshot) throws -> [String: Any] {
        [key: try JSONEncoder().encode(snapshot)]
    }

    public static func encode(_ commands: [WatchCommand]) throws -> [String: Any] {
        [key: try JSONEncoder().encode(commands)]
    }

    /// The snapshot in `payload`, or nil if there is none that can be read.
    public static func snapshot(from payload: [String: Any]) -> WorkoutSnapshot? {
        decode(WorkoutSnapshot.self, from: payload)
    }

    /// The commands in `payload`, or nil if there are none that can be read.
    public static func commands(from payload: [String: Any]) -> [WatchCommand]? {
        decode([WatchCommand].self, from: payload)
    }

    private static func decode<Value: Decodable>(_ type: Value.Type, from payload: [String: Any]) -> Value? {
        guard let data = payload[key] as? Data else { return nil }
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            logger.error("Reading a phone–Watch payload failed: \(String(describing: error), privacy: .public)")
            return nil
        }
    }
}
