import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct BodyWeightLogTests {
    let ctx: ModelContext
    let now = Date(timeIntervalSince1970: 1_700_000_000)

    init() throws {
        ctx = try makeContext()
    }

    private func hoursAgo(_ hours: Double) -> Date {
        now.addingTimeInterval(-hours * 3600)
    }

    private func save(id: UUID? = nil, _ date: Date? = nil, kg: Double, waist: Double? = nil) throws {
        try BodyWeightLog.save(id: id, date: date ?? now, weightKg: kg, waistCm: waist, now: now, in: ctx)
    }

    private func entries() throws -> [BodyWeightEntry] {
        try BodyWeightLog.entries(in: ctx)
    }

    // MARK: Adding, changing and deleting

    @Test func anEmptyStoreHasNoEntries() throws {
        #expect(try entries().isEmpty)
    }

    @Test func addsAnEntryAndSavesIt() throws {
        try save(hoursAgo(1), kg: 80.4, waist: 85)

        let entry = try #require(try entries().first)
        #expect(entry.date == hoursAgo(1))
        #expect(entry.weightKg == 80.4)
        #expect(entry.waistCm == 85)
        #expect(ctx.hasChanges == false)
        #expect(try ProgressReader.overview(now: now, in: ctx).latestWeightKg == 80.4)
    }

    @Test func newestFirstAlsoOnOneDay() throws {
        try save(hoursAgo(2), kg: 80.2)
        try save(hoursAgo(72), kg: 81)
        try save(hoursAgo(1), kg: 80.4)

        #expect(try entries().map(\.weightKg) == [80.4, 80.2, 81])
    }

    @Test func entriesAtTheSameMomentAgreeWithTheTab() throws {
        for kg in [80.0, 81, 82, 83] {
            try save(kg: kg)
        }

        let latest = try #require(try entries().first)
        #expect(try ProgressReader.overview(now: now, in: ctx).latestWeightKg == latest.weightKg)
    }

    @Test func changesOnlyTheEntryWithTheID() throws {
        try save(hoursAgo(48), kg: 81, waist: 86)
        try save(hoursAgo(24), kg: 80)
        let old = try #require(try entries().last)

        try save(id: old.id, hoursAgo(1), kg: 79.5)

        let changed = BodyWeightEntry(id: old.id, date: hoursAgo(1), weightKg: 79.5, waistCm: nil)
        #expect(try entries().first == changed)
        #expect(try entries().map(\.weightKg) == [79.5, 80])
    }

    @Test func changingAnEntryThatIsGoneAddsNothing() throws {
        #expect(throws: BodyWeightError.entryGone) { try save(id: UUID(), kg: 80) }
        #expect(try entries().isEmpty)
    }

    @Test func deletesOnlyTheEntryWithTheID() throws {
        try save(hoursAgo(2), kg: 81)
        try save(hoursAgo(1), kg: 80)
        let latest = try #require(try entries().first)

        try BodyWeightLog.delete(id: latest.id, in: ctx)
        try BodyWeightLog.delete(id: latest.id, in: ctx)

        #expect(try entries().map(\.weightKg) == [81])
        #expect(ctx.hasChanges == false)
    }

    // MARK: Refused values

    @Test(arguments: [
        (19.9, nil), (300.1, nil), (-5, nil), (.nan, nil), (.infinity, nil),
        (80, 29), (80, 200.1), (80, .nan),
    ] as [(Double, Double?)])
    func valuesOutOfRangeSaveNothing(kg: Double, waist: Double?) throws {
        try save(kg: 82, waist: 85)
        let before = try entries()

        #expect(throws: BodyWeightError.outOfRange) { try save(kg: kg, waist: waist) }
        #expect(throws: BodyWeightError.outOfRange) { try save(id: before[0].id, kg: kg, waist: waist) }

        #expect(try entries() == before)
        #expect(ctx.hasChanges == false)
    }

    @Test(arguments: [(20, 30), (300, 200)] as [(Double, Double)])
    func theLimitsThemselvesAreAccepted(kg: Double, waist: Double) throws {
        try save(kg: kg, waist: waist)
        #expect(try entries().map(\.weightKg) == [kg])
    }

    @Test func aFutureDateSavesNothing() throws {
        #expect(throws: BodyWeightError.futureDate) { try save(now.addingTimeInterval(1), kg: 80) }
        #expect(try entries().isEmpty)
    }

    // MARK: Typed numbers

    @Test(arguments: [
        ("80,4", "de_DE", 80.4), ("80.4", "en_US", 80.4), (" 80.4 ", "en_IN", 80.4), ("80", "en_US", 80),
        // The other decimal mark must not cut the number short.
        ("80,4", "en_US", 80.4), ("80.4", "de_DE", 80.4),
        // Halfway through typing.
        ("80.", "en_US", 80), ("80,", "de_DE", 80),
        ("٨٠٫٤", "ar_EG", 80.4),
    ])
    func readsANumber(text: String, locale: String, expected: Double) {
        #expect(BodyWeightLog.number(from: text, locale: Locale(identifier: locale)) == expected)
    }

    @Test(arguments: ["", " ", "abc", "-5", "80abc", "8 0", "80.4.5", "1,2,3", "1e2", "nan", "∞", ".", "80²", "😀"])
    func otherTextCantBeSaved(text: String) {
        for locale in ["en_US", "de_DE"] {
            let number = BodyWeightLog.number(from: text, locale: Locale(identifier: locale))
            #expect(number.map(BodyWeightLog.weightRange.contains) != true)
        }
    }

    @Test func aVeryLongNumberCantBeSaved() {
        let number = BodyWeightLog.number(from: String(repeating: "9", count: 500), locale: Locale(identifier: "en_US"))
        #expect(number.map(BodyWeightLog.weightRange.contains) != true)
    }

    // MARK: A store file

    @Test func worksOnAStoreFileOnDisk() throws {
        try withTemporaryStore { url in
            func open() throws -> ModelContext { ModelContext(try WorkoutStore.makeContainer(url: url)) }
            let writer = try open()
            for (hours, kg) in [(30.0, 82.0), (2, 81), (1, 80), (1, 79)] {
                try BodyWeightLog.save(id: nil, date: hoursAgo(hours), weightKg: kg, waistCm: 85, now: now, in: writer)
            }
            let latest = try #require(try BodyWeightLog.entries(in: writer).first)

            let changer = try open()
            #expect(try BodyWeightLog.entries(in: changer).first == latest)
            #expect(try ProgressReader.overview(now: now, in: changer).latestWeightKg == latest.weightKg)
            try BodyWeightLog.save(id: latest.id, date: now, weightKg: 78, waistCm: 84, now: now, in: changer)
            let oldest = try #require(try BodyWeightLog.entries(in: changer).last)
            try BodyWeightLog.delete(id: oldest.id, in: changer)

            let entries = try BodyWeightLog.entries(in: try open())
            #expect(entries.first == BodyWeightEntry(id: latest.id, date: now, weightKg: 78, waistCm: 84))
            #expect(entries.count == 3)
            #expect(entries.last?.weightKg == 81)
        }
    }

    @Test func aFailedSaveRollsBack() throws {
        try withTemporaryStore { url in
            let writer = ModelContext(try WorkoutStore.makeContainer(url: url))
            try BodyWeightLog.save(id: nil, date: now, weightKg: 80, waistCm: nil, now: now, in: writer)
            // The same store opened read-only, so that every save fails.
            let schema = Schema(versionedSchema: WorkoutSchemaV2.self)
            let readOnly = ModelContext(try ModelContainer(
                for: schema, configurations: ModelConfiguration(schema: schema, url: url, allowsSave: false)
            ))
            let before = try BodyWeightLog.entries(in: readOnly)
            let id = try #require(before.first).id

            #expect(throws: (any Error).self) {
                try BodyWeightLog.save(id: nil, date: now, weightKg: 81, waistCm: nil, now: now, in: readOnly)
            }
            #expect(throws: (any Error).self) {
                try BodyWeightLog.save(id: id, date: now, weightKg: 81, waistCm: nil, now: now, in: readOnly)
            }
            #expect(throws: (any Error).self) { try BodyWeightLog.delete(id: id, in: readOnly) }

            #expect(readOnly.hasChanges == false)
            #expect(try BodyWeightLog.entries(in: readOnly) == before)
        }
    }
}
