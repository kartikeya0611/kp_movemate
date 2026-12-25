import Foundation
import Testing
@testable import WorkoutCore

struct InboxAddressTests {
    private let key = "app-key-for-tests-0000000000000000"

    @Test(arguments: [
        "https://inbox.example", " https://inbox.example/ ", "https://inbox.example/mcp",
        "https://inbox.example/mcp/\n", "inbox.example", "inbox.example/mcp", "HTTPS://Inbox.Example",
    ])
    func tidiesWhatWasTyped(address: String) throws {
        let read = try InboxAddress(address: address, key: key)
        #expect(read.url.absoluteString == "https://inbox.example")
        #expect(read.key == key)
    }

    @Test(arguments: [
        "app-key-for-tests-0000000000000000", "  app-key-for-tests-0000000000000000\n",
        "Bearer app-key-for-tests-0000000000000000\n", "bearer   app-key-for-tests-0000000000000000",
    ])
    func keepsOnlyTheBareKey(typed: String) throws {
        #expect(try InboxAddress(address: "inbox.example", key: typed).key == key)
    }

    @Test func acceptsAKeyOfExactly32Characters() throws {
        let shortest = String(repeating: "k", count: 32)
        #expect(try InboxAddress(address: "inbox.example", key: shortest).key == shortest)
    }

    @Test(arguments: [
        ("http://inbox.example", InboxAddressError.notHTTPS),
        ("ftp://inbox.example", .notHTTPS),
        ("", .notAnAddress),
        ("  \n", .notAnAddress),
        ("https://", .notAnAddress),
        ("inbox", .notAnAddress),
        ("inbox example.com", .notAnAddress),
        ("https://someone@inbox.example", .notAnAddress),
        ("https://someone:secret@inbox.example", .notAnAddress),
        ("https://inbox.example?key=1", .notAnAddress),
        ("https://inbox.example#top", .notAnAddress),
        ("https://inbox.example/app/sync", .notAnAddress),
    ])
    func refusesAnAddressThatCantBeUsed(address: String, expected: InboxAddressError) {
        #expect(throws: expected) { try InboxAddress(address: address, key: key) }
    }

    @Test(arguments: ["", "Bearer ", String(repeating: "k", count: 31), "Bearer " + String(repeating: "k", count: 31)])
    func refusesAShortKey(typed: String) {
        #expect(throws: InboxAddressError.keyTooShort) { try InboxAddress(address: "inbox.example", key: typed) }
    }

    @Test(arguments: [InboxAddressError.notHTTPS, .notAnAddress, .keyTooShort])
    func everyRefusalHasAMessage(error: InboxAddressError) {
        #expect(error.errorDescription?.hasSuffix(".") == true)
    }

    @Test func neverPrintsTheKey() throws {
        let address = try InboxAddress(address: "inbox.example", key: key)
        var dumped = ""
        dump(address, to: &dumped)
        var wrapped = ""
        dump([Optional(address)], to: &wrapped)
        for text in ["\(address)", String(describing: address), String(reflecting: address), dumped, wrapped] {
            #expect(!text.contains(key))
            #expect(text.contains("inbox.example"))
        }
    }

    @Test func survivesBeingStored() throws {
        let address = try InboxAddress(address: "inbox.example", key: key)
        let stored = try JSONEncoder().encode(address)
        #expect(try JSONDecoder().decode(InboxAddress.self, from: stored) == address)
    }
}
