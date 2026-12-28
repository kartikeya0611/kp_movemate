import CryptoKit
import Foundation
import Testing
@testable import WorkoutCore

struct BackupFileTests {
    private static let createdAt = Date(timeIntervalSinceReferenceDate: 810_000_000.5)

    private func encode(_ data: BackupData) throws -> EncodedBackup {
        try BackupFile.encode(data, createdAt: Self.createdAt, appVersion: "0.1.0", install: "3f9a2c1b")
    }

    private func text(_ data: BackupData) throws -> String {
        String(decoding: try encode(data).bytes, as: UTF8.self)
    }

    /// The header line and the data text of an encoded file.
    private func parts(_ data: BackupData) throws -> (header: String, data: String) {
        let text = try text(data)
        let mark = try #require(text.range(of: "\n\"data\":"))
        return (String(text[..<mark.lowerBound]), String(text[mark.upperBound...].dropLast()))
    }

    /// A file holding `body` as it stands, with a checksum that matches it.
    private func file(_ body: String, headerOf data: BackupData) throws -> Data {
        let original = try parts(data)
        let checksum = SHA256.hash(data: Data(body.utf8))
            .map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }
            .joined()
        let header = original.header.replacing(try encode(data).header.checksum, with: checksum)
        return Data("\(header)\n\"data\":\(body)}".utf8)
    }

    private func expectRefused(_ bytes: Data, _ error: BackupFileError, _ comment: Comment,
                               sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(throws: error, comment, sourceLocation: sourceLocation) { _ = try BackupFile.read(bytes) }
    }

    @Test func roundTrip() throws {
        let data = makeBackupData()
        let encoded = try encode(data)

        let read = try BackupFile.read(encoded.bytes)

        #expect(read.data == data.sorted())
        #expect(read.header == encoded.header)
        #expect(read.header.format == "workout-backup")
        #expect(read.header.version == 1)
        #expect(read.header.createdAt == Self.createdAt)
        #expect(read.header.appVersion == "0.1.0")
        #expect(read.header.install == "3f9a2c1b")
        #expect(read.header.counts == BackupCounts(workouts: 4, planDays: 3, bodyMetrics: 3))
        #expect(try BackupFile.checksum(of: data) == read.header.checksum)

        var reordered = data
        reordered.exercises.reverse()
        reordered.planDays.reverse()
        reordered.planExercises.reverse()
        reordered.workouts.reverse()
        reordered.workoutExercises.reverse()
        reordered.workoutSets.reverse()
        reordered.bodyMetrics.reverse()
        #expect(reordered != data)
        #expect(try encode(reordered).header.checksum == encoded.header.checksum)
        #expect(try encode(reordered).bytes == encoded.bytes)
    }

    @Test func dates() {
        #expect(BackupDate.text(Date(timeIntervalSinceReferenceDate: 0)) == "2001-01-01T00:00:00Z")
        #expect(BackupDate.text(Date(timeIntervalSinceReferenceDate: 800_000_000.5))
            == "2026-05-09T06:13:20.500000000Z")

        var random = SeededNumbers(state: 2026)
        // 1970 to 2100, in seconds from 2001.
        let range = -978_307_200.0 ... 3_124_137_600.0
        var values = (0 ..< 10_000).map { _ in Double.random(in: range, using: &random) }
        values += [0, 1, -1, 800_000_000, -86_400, -86_400.000_000_123_456, 0.999_999_999_9, 1.000_000_000_01]
        var samples = values.map(Date.init(timeIntervalSinceReferenceDate:))
        samples.append(.now)

        let changed = samples.filter { BackupDate.date(BackupDate.text($0)) != $0 }

        #expect(changed.map(\.timeIntervalSinceReferenceDate) == [])
    }

    @Test func textThatIsNotADate() {
        for text in ["", "Z", "yesterday", "2026-12-28", "2026-12-28T14:10:05", "2026-12-28T14:10:05.Z",
                     "2026-12-28T14:10:05.1x2Z", "2026-12-28T14:10:05+05:30", "2026-13-45T14:10:05Z"] {
            #expect(BackupDate.date(text) == nil, "\(text)")
        }
    }

    @Test func awkwardText() throws {
        let awkward = "A \"quote\", a back\\slash, 🏋️, a/slash,\nand \n\"data\": too}"
        var data = makeBackupData()
        data.exercises[0].name = awkward
        data.exercises[0].formCues = [awkward]
        data.planDays[0].notes = awkward
        data.workouts[0].notes = awkward

        let read = try BackupFile.read(encode(data).bytes)

        #expect(read.data == data.sorted())
    }

    @Test func isPlainJSON() throws {
        let object = try JSONSerialization.jsonObject(with: encode(makeBackupData()).bytes)

        let file = try #require(object as? [String: Any])
        #expect(file.keys.sorted() == ["data", "header"])
    }

    @Test func checksumIsOfTheBytesAsTheyStand() throws {
        let data = makeBackupData()
        // The same data written another way, as a later app or iOS might write it.
        let body = try " " + parts(data).data + " "

        let read = try BackupFile.read(file(body, headerOf: data))

        #expect(read.data == data.sorted())
    }

    @Test func refused() throws {
        expectRefused(Data(), .notABackup, "empty")
        expectRefused(Data("{}".utf8), .notABackup, "empty object")
        expectRefused(try seedPlanData(), .notABackup, "a Muse plan")

        let data = makeBackupData()
        let whole = try text(data)
        let original = try parts(data)

        let otherFormat = whole.replacing("\"workout-backup\"", with: "\"something-else\"")
        expectRefused(Data(otherFormat.utf8), .notABackup, "another format")

        let newer = whole.replacing("\"version\":1}", with: "\"version\":2}")
        #expect(newer != whole)
        expectRefused(Data(newer.utf8), .newerVersion, "version 2")
        let unknownShape = "{\"header\":{\"format\":\"workout-backup\",\"shiny\":[1],\"version\":2},\n\"data\":[true]}"
        expectRefused(Data(unknownShape.utf8), .newerVersion, "version 2 with another header and data")

        let bytes = Data(whole.utf8)
        // Cut anywhere from the end of the header to one byte short of the whole file.
        let headerEnd = original.header.utf8.count - 1
        for step in 0 ..< 20 {
            let length = headerEnd + (bytes.count - 1 - headerEnd) * step / 19
            expectRefused(bytes.prefix(length), .damaged, "cut to \(length) of \(bytes.count)")
        }
        expectRefused(bytes.prefix(headerEnd - 20), .notABackup, "cut inside the header")

        let changedDigit = whole.replacing("\"reps\":30", with: "\"reps\":31")
        #expect(changedDigit != whole)
        expectRefused(Data(changedDigit.utf8), .damaged, "one changed digit")

        for name in ["workouts", "planDays", "bodyMetrics"] {
            let count = name == "workouts" ? 4 : 3
            let changed = whole.replacing("\"\(name)\":\(count)", with: "\"\(name)\":9")
            #expect(changed != whole)
            expectRefused(Data(changed.utf8), .damaged, "changed count of \(name)")
        }
    }

    @Test func onlyWhitespaceMayFollowTheFile() throws {
        let data = makeBackupData()
        let bytes = try encode(data).bytes

        for tail in ["\n", " \t\r\n"] {
            #expect(try BackupFile.read(bytes + Data(tail.utf8)).data == data.sorted())
        }
        for tail in ["x", "\n{", " ,", "\u{0}", "\n\u{0}\u{0}", "\u{A0}", "\u{C}"] {
            expectRefused(bytes + Data(tail.utf8), .damaged, "followed by \(tail.debugDescription)")
        }
    }

    @Test func thisVersionWithABrokenHeader() {
        let broken = "{\"header\":{\"format\":\"workout-backup\",\"version\":1},\n\"data\":{}}"
        expectRefused(Data(broken.utf8), .damaged, "a version 1 stamp and nothing else")
    }

    @Test func badLinks() throws {
        let missing = backupID(999)
        let breakages: [(Comment, (inout BackupData) -> Void)] = [
            ("two exercises with one id", { $0.exercises.append($0.exercises[0]) }),
            ("two plan days with one id", { $0.planDays.append($0.planDays[0]) }),
            ("two plan rows with one id", { $0.planExercises.append($0.planExercises[0]) }),
            ("two workouts with one id", { $0.workouts.append($0.workouts[0]) }),
            ("two slots with one id", { $0.workoutExercises.append($0.workoutExercises[0]) }),
            ("two sets with one id", { $0.workoutSets.append($0.workoutSets[0]) }),
            ("two measurements with one id", { $0.bodyMetrics.append($0.bodyMetrics[0]) }),
            ("plan row to day", { $0.planExercises[0].planDay = missing }),
            ("plan row to exercise", { $0.planExercises[0].exercise = missing }),
            ("workout to day", { $0.workouts[0].planDay = missing }),
            ("slot to workout", { $0.workoutExercises[0].workout = missing }),
            ("slot to exercise", { $0.workoutExercises[0].exercise = missing }),
            ("set to workout", { $0.workoutSets[0].workout = missing }),
            ("set to slot", { $0.workoutSets[0].workoutExercise = missing }),
            ("set to exercise", { $0.workoutSets[0].exercise = missing }),
        ]
        for (name, breakIt) in breakages {
            var data = makeBackupData()
            breakIt(&data)
            expectRefused(try encode(data).bytes, .damaged, name)
        }

        let data = makeBackupData()
        let body = try parts(data).data
        for (old, new) in [("\"warmup\"", "\"sideways\""), ("\"weightKg\":29.5", "\"weightKg\":1e999")] {
            let changed = body.replacing(old, with: new)
            #expect(changed != body)
            expectRefused(try file(changed, headerOf: data), .damaged, "\(new)")
        }
    }

    @Test func numbersThatAreNotFiniteAreNotWritten() {
        var weight = makeBackupData()
        weight.bodyMetrics[0].weightKg = .nan
        #expect(throws: EncodingError.self) { _ = try encode(weight) }

        var date = makeBackupData()
        date.bodyMetrics[0].measuredAt = Date(timeIntervalSinceReferenceDate: .infinity)
        #expect(throws: EncodingError.self) { _ = try encode(date) }
    }

    @Test func messages() {
        #expect(BackupFileError.notABackup.message == "This isn't a backup from this app.")
        #expect(BackupFileError.newerVersion.message
            == "This backup was made by a newer version of the app. Update the app first.")
        #expect(BackupFileError.damaged.message == "This backup is damaged.")
    }

    /// `Fixtures/backup-v1.json` is a version 1 file as the first app wrote it. Never regenerate it: files like it
    /// are in the user's iCloud, and every later app has to read them. A new field, model or enum case raises
    /// `BackupFile.version`; this file then still reads, with the new field empty or at its default, which is
    /// what to give it here.
    @Test func fixture() throws {
        let url = try #require(Bundle.module.url(forResource: "Fixtures/backup-v1", withExtension: "json"))

        let read = try BackupFile.read(Data(contentsOf: url))

        #expect(read.data == Self.versionOne)
        #expect(read.header.format == "workout-backup")
        #expect(read.header.version == 1)
        #expect(read.header.createdAt == Date(timeIntervalSinceReferenceDate: 820_000_000.123_456))
        #expect(read.header.appVersion == "0.1.0")
        #expect(read.header.install == "0a1b2c3d")
        #expect(read.header.counts == BackupCounts(workouts: 4, planDays: 2, bodyMetrics: 2))
    }

    private static let versionOne = BackupData(
        exercises: [
            ExerciseRow(
                id: backupID(1), name: "Fixture Row", primaryMuscles: ["back", "biceps"], equipment: "cable",
                demoVideoName: "row-demo", formCues: ["Chest up", "Pull to the ribs"], isUnilateral: true,
                defaultRestSeconds: 75),
            ExerciseRow(
                id: backupID(2), name: "Fixture Walk", primaryMuscles: ["cardio"], equipment: "treadmill",
                demoVideoName: nil, formCues: [], isUnilateral: false, defaultRestSeconds: 0),
        ],
        planDays: [
            PlanDayRow(id: backupID(3), name: "Pull", sortOrder: 0, notes: "Say \"go\" 🏋️\nthen pull"),
            PlanDayRow(id: backupID(4), name: "Rest", sortOrder: 1, notes: nil),
        ],
        planExercises: [
            PlanExerciseRow(
                id: backupID(5), planDay: backupID(3), exercise: backupID(1), sortOrder: 0, targetSets: 3,
                repRangeLow: 8, repRangeHigh: 12, restSeconds: 90, notes: "Each side", supersetGroup: 1),
            PlanExerciseRow(
                id: backupID(6), planDay: nil, exercise: nil, sortOrder: 1, targetSets: 1,
                repRangeLow: nil, repRangeHigh: nil, restSeconds: 0, notes: "", supersetGroup: nil),
        ],
        workouts: [
            WorkoutRow(
                id: backupID(7), planDay: backupID(3), title: "Pull",
                startedAt: Date(timeIntervalSinceReferenceDate: 800_000_000.25),
                finishedAt: Date(timeIntervalSinceReferenceDate: 800_003_600), durationMinutes: 60,
                source: .app, notes: "Good day"),
            WorkoutRow(
                id: backupID(8), planDay: nil, title: "From Muse",
                startedAt: Date(timeIntervalSinceReferenceDate: 700_000_000), finishedAt: nil,
                durationMinutes: nil, source: .museImport, notes: nil),
            WorkoutRow(
                id: backupID(9), planDay: nil, title: "From Movemate",
                startedAt: Date(timeIntervalSinceReferenceDate: 600_000_000), finishedAt: nil,
                durationMinutes: nil, source: .movemate, notes: nil),
            WorkoutRow(
                id: backupID(10), planDay: nil, title: "From the dashboard",
                startedAt: Date(timeIntervalSinceReferenceDate: -86_400), finishedAt: nil,
                durationMinutes: nil, source: .dashboard, notes: nil),
        ],
        workoutExercises: [
            WorkoutExerciseRow(
                id: backupID(11), workout: backupID(7), exercise: backupID(1), sortOrder: 0, targetSets: 3,
                repRangeLow: 8, repRangeHigh: 12, restSeconds: 90, notes: "Strap", supersetGroup: 2),
            WorkoutExerciseRow(
                id: backupID(12), workout: nil, exercise: nil, sortOrder: 1, targetSets: 1,
                repRangeLow: nil, repRangeHigh: nil, restSeconds: 0, notes: "", supersetGroup: nil),
        ],
        workoutSets: [
            WorkoutSetRow(
                id: backupID(13), workout: backupID(7), workoutExercise: backupID(11), rowOrder: 0,
                exercise: backupID(1), setIndex: 1, setType: .warmup, weightKg: 22.5, reps: 10, side: .left,
                durationMinutes: nil, speedKmh: nil, inclinePercent: nil,
                completedAt: Date(timeIntervalSinceReferenceDate: 800_000_100.5), targetRestSeconds: 90,
                actualRestSeconds: 104),
            WorkoutSetRow(
                id: backupID(14), workout: backupID(7), workoutExercise: backupID(11), rowOrder: 1,
                exercise: backupID(1), setIndex: 1, setType: .drop, weightKg: 17.25, reps: 8, side: .right,
                durationMinutes: nil, speedKmh: nil, inclinePercent: nil, completedAt: nil,
                targetRestSeconds: nil, actualRestSeconds: nil),
            WorkoutSetRow(
                id: backupID(15), workout: nil, workoutExercise: nil, rowOrder: 2, exercise: backupID(2),
                setIndex: 1, setType: .normal, weightKg: nil, reps: nil, side: nil, durationMinutes: 15.5,
                speedKmh: 5.6, inclinePercent: 1.5, completedAt: nil, targetRestSeconds: nil,
                actualRestSeconds: nil),
        ],
        bodyMetrics: [
            BodyMetricRow(
                id: backupID(16), measuredAt: Date(timeIntervalSinceReferenceDate: 800_000_000),
                weightKg: 71.4, waistCm: 82.5),
            BodyMetricRow(
                id: backupID(17), measuredAt: Date(timeIntervalSinceReferenceDate: 800_086_400),
                weightKg: 71.2, waistCm: nil),
        ])
}

/// The same "random" numbers on every run (SplitMix64).
private struct SeededNumbers: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
