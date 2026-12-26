import Foundation

/// Why connecting to the inbox didn't work, in plain words, and the field it is about.
public struct ConnectProblem: Equatable, Sendable {
    public enum Field: Sendable {
        case address, key
    }

    /// Nil when neither field is known to be wrong.
    public let field: Field?
    public let text: String

    public init(_ error: InboxAddressError) {
        field = error == .keyTooShort ? .key : .address
        text = error.localizedDescription
    }

    public init(_ problem: SendingProblem) {
        switch problem {
        case .keyRefused:
            field = .key
            text = "The inbox refused the key. Copy your app key again."
        case .notSent:
            field = nil
            text = "The inbox didn't answer as expected. Check the address and your connection, then try again."
        case .addressNotSaved:
            field = nil
            text = "The inbox answered, but your iPhone couldn't save the address and key. Try again."
        }
    }
}
