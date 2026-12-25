import Foundation

/// Why the address or key the user typed can't be used.
public enum InboxAddressError: Error, Equatable, LocalizedError {
    case notHTTPS, notAnAddress, keyTooShort

    public var errorDescription: String? {
        switch self {
        case .notHTTPS:
            "The address must start with https://."
        case .notAnAddress:
            "That isn't a web address. Copy the inbox's address again."
        case .keyTooShort:
            "That key is too short. It has at least \(InboxAddress.minimumKeyLength) characters."
        }
    }
}

/// Where the inbox is, and the key to the app's door. Printing it shows the address only.
public struct InboxAddress: Codable, Equatable, Sendable {
    /// The same as in `inbox/worker.js`.
    static let minimumKeyLength = 32

    public let url: URL
    public let key: String

    /// Takes what the user typed or pasted: `https://` may be missing, and `/`, Muse's `/mcp` or `Bearer ` may
    /// have come along.
    public init(address: String, key: String) throws(InboxAddressError) {
        url = try Self.url(from: address.trimmingCharacters(in: .whitespacesAndNewlines))

        var bare = key.trimmingCharacters(in: .whitespacesAndNewlines)
        if let prefix = bare.range(of: "bearer ", options: [.anchored, .caseInsensitive]) {
            bare = String(bare[prefix.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard bare.count >= Self.minimumKeyLength else { throw .keyTooShort }
        self.key = bare
    }

    private static func url(from typed: String) throws(InboxAddressError) -> URL {
        let full = typed.contains("://") ? typed : "https://\(typed)"
        guard var parts = URLComponents(string: full) else { throw .notAnAddress }
        guard parts.scheme?.lowercased() == "https" else { throw .notHTTPS }
        // A host has a dot and no characters that would have to be escaped. The inbox is at its root.
        guard let host = parts.encodedHost?.lowercased(), host.contains("."), !host.contains("%"),
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil,
              ["", "/", "/mcp", "/mcp/"].contains(parts.path)
        else { throw .notAnAddress }
        parts.scheme = "https"
        parts.encodedHost = host
        parts.path = ""
        guard let url = parts.url else { throw .notAnAddress }
        return url
    }
}

extension InboxAddress: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String { "InboxAddress(\(url.absoluteString))" }
    public var debugDescription: String { description }
    /// What `dump` and the debugger show.
    public var customMirror: Mirror { Mirror(self, children: ["url": url]) }
}
