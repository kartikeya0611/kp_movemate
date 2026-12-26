import Foundation
import Testing
@testable import WorkoutCore

@MainActor
struct MuseConnectionTests {
    private let memory = MuseMemory(defaults: InMemoryDefaults())
    private let now = Date(timeIntervalSince1970: 1_780_000_000)

    // MARK: State

    private struct Case {
        let wasConnected: Bool, isOn: Bool, hasAddress: Bool
        let state: MuseConnectionState, deletes: Bool
    }

    /// Only an address the app remembers connecting to counts. The Keychain keeps items after the app is
    /// deleted, so one without that memory is left over from an earlier install.
    @Test func theStateNeedsBothTheMemoryAndTheAddress() {
        let cases = [
            Case(wasConnected: false, isOn: false, hasAddress: false, state: .notSetUp, deletes: false),
            Case(wasConnected: false, isOn: false, hasAddress: true, state: .notSetUp, deletes: true),
            Case(wasConnected: false, isOn: true, hasAddress: false, state: .notSetUp, deletes: false),
            Case(wasConnected: false, isOn: true, hasAddress: true, state: .notSetUp, deletes: true),
            Case(wasConnected: true, isOn: false, hasAddress: false, state: .notSetUp, deletes: false),
            Case(wasConnected: true, isOn: false, hasAddress: true, state: .off, deletes: false),
            Case(wasConnected: true, isOn: true, hasAddress: false, state: .notSetUp, deletes: false),
            Case(wasConnected: true, isOn: true, hasAddress: true, state: .on, deletes: false),
        ]
        for item in cases {
            memory.wasConnected = item.wasConnected
            memory.isOn = item.isOn
            let result = memory.connectionState(hasSavedAddress: item.hasAddress)
            #expect(result.state == item.state, "\(item)")
            #expect(result.deleteSavedAddress == item.deletes, "\(item)")
        }
    }

    // MARK: Problems

    @Test func aRefusedKeyIsAProblemAtOnce() {
        memory.isOn = true
        memory.unsentSince = now
        #expect(memory.sendingProblem(at: now) == nil)
        memory.keyIsRefused = true
        #expect(memory.sendingProblem(at: now) == .keyRefused)
    }

    @Test func anythingUnsentIsAProblemAfterADay() {
        memory.isOn = true
        #expect(memory.sendingProblem(at: now) == nil)
        memory.unsentSince = now
        #expect(memory.sendingProblem(at: now + 86_399) == nil)
        #expect(memory.sendingProblem(at: now + 86_400) == .notSent(since: now))
    }

    /// Everything was sent, so there is nothing to tell the user however long the inbox can't be reached.
    @Test func failingWithNothingUnsentIsNoProblem() {
        memory.isOn = true
        memory.failingSince = now
        #expect(memory.sendingProblem(at: now + 1_000_000) == nil)
    }

    @Test func nothingIsAProblemWhileOff() {
        memory.keyIsRefused = true
        memory.unsentSince = now
        #expect(memory.sendingProblem(at: now + 1_000_000) == nil)
    }

    // MARK: Trying again

    @Test func onlyAFailedSyncIsRetried() {
        memory.isOn = true
        #expect(memory.sendsChanges)
        #expect(!memory.shouldRetry)
        memory.failingSince = now
        #expect(memory.shouldRetry)
    }

    @Test func aRefusedKeyWaitsForTheUser() {
        memory.isOn = true
        memory.failingSince = now
        memory.keyIsRefused = true
        #expect(!memory.sendsChanges)
        #expect(!memory.shouldRetry)
    }

    @Test func nothingIsRetriedWhileOff() {
        memory.failingSince = now
        #expect(!memory.sendsChanges)
        #expect(!memory.shouldRetry)
    }
}
