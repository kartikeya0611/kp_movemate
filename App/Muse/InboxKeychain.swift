import Foundation
import Security
import WorkoutCore

/// Keeps the inbox's address and key together as one item in the Keychain, readable only on this iPhone.
struct InboxKeychain {
    /// Only the system's code: an error must never hold the key.
    struct KeychainError: Error {
        let status: OSStatus
    }

    private var item: [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: "io.github.kartikeya0611.workout.muse-inbox",
            kSecAttrAccount: "inbox",
            kSecAttrSynchronizable: false,
        ]
    }

    /// Nil when nothing usable is saved. Throws when the Keychain can't be read, so that it isn't taken for empty.
    func load() throws(KeychainError) -> InboxAddress? {
        var query = item
        query[kSecReturnData] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status != errSecItemNotFound else { return nil }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
        return (result as? Data).flatMap { try? JSONDecoder().decode(InboxAddress.self, from: $0) }
    }

    /// Replaces what was saved before. If it fails, that is still there.
    func save(_ address: InboxAddress) throws {
        let values: [CFString: Any] = [
            kSecValueData: try JSONEncoder().encode(address),
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        var status = SecItemUpdate(item as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(item.merging(values) { _, new in new } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    func delete() throws(KeychainError) {
        let status = SecItemDelete(item as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError(status: status) }
    }
}
