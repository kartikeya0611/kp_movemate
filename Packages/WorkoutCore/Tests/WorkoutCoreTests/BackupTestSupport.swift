import CryptoKit
import Foundation
@testable import WorkoutCore

/// A made-up id that is easy to read in a failure.
func backupID(_ number: Int) -> UUID {
    let text = String(number)
    let tail = String(repeating: "0", count: 12 - text.count) + text
    return UUID(uuidString: "00000000-0000-4000-8000-\(tail)") ?? UUID()
}

/// A made-up backup: every field of every row filled with a value of its own, every enum case, every link,
/// and in each list a row whose links and optional values are empty.
func makeBackupData() -> BackupData {
    let day = Date(timeIntervalSinceReferenceDate: 800_000_000)
    func moment(_ offset: Double) -> Date { day.addingTimeInterval(offset) }

    return BackupData(
        exercises: [
            ExerciseRow(
                id: backupID(101), name: "Made-up Press", primaryMuscles: ["chest", "triceps"],
                equipment: "barbell", demoVideoName: "press-demo", formCues: ["Sit tall", "Press up"],
                isUnilateral: false, defaultRestSeconds: 91),
            ExerciseRow(
                id: backupID(102), name: "Made-up Curl", primaryMuscles: ["biceps"],
                equipment: "dumbbell", demoVideoName: "curl-demo", formCues: ["Elbows still"],
                isUnilateral: true, defaultRestSeconds: 62),
            ExerciseRow(
                id: backupID(103), name: "Made-up Walk", primaryMuscles: [],
                equipment: "treadmill", demoVideoName: nil, formCues: [],
                isUnilateral: false, defaultRestSeconds: 0),
        ],
        planDays: [
            PlanDayRow(id: backupID(201), name: "Upper", sortOrder: 1, notes: "Start light"),
            PlanDayRow(id: backupID(202), name: "Arms", sortOrder: 2, notes: "Short day"),
            PlanDayRow(id: backupID(203), name: "Spare", sortOrder: 3, notes: nil),
        ],
        planExercises: [
            PlanExerciseRow(
                id: backupID(301), planDay: backupID(201), exercise: backupID(101), sortOrder: 4,
                targetSets: 5, repRangeLow: 6, repRangeHigh: 7, restSeconds: 120, notes: "Slow",
                supersetGroup: 8),
            PlanExerciseRow(
                id: backupID(302), planDay: backupID(202), exercise: backupID(102), sortOrder: 9,
                targetSets: 3, repRangeLow: 10, repRangeHigh: 12, restSeconds: 45, notes: "Squeeze",
                supersetGroup: 11),
            PlanExerciseRow(
                id: backupID(303), planDay: nil, exercise: nil, sortOrder: 13,
                targetSets: 1, repRangeLow: nil, repRangeHigh: nil, restSeconds: 0, notes: "",
                supersetGroup: nil),
        ],
        workouts: [
            WorkoutRow(
                id: backupID(401), planDay: backupID(201), title: "Upper", startedAt: moment(0.25),
                finishedAt: moment(3600.5), durationMinutes: 60, source: .app, notes: "Felt good"),
            WorkoutRow(
                id: backupID(402), planDay: backupID(202), title: "Arms", startedAt: moment(86_400),
                finishedAt: moment(88_200), durationMinutes: 30, source: .museImport, notes: "Busy gym"),
            WorkoutRow(
                id: backupID(403), planDay: nil, title: "Older", startedAt: moment(-90_000_000),
                finishedAt: nil, durationMinutes: nil, source: .movemate, notes: nil),
            WorkoutRow(
                id: backupID(404), planDay: nil, title: "Oldest", startedAt: moment(-99_000_000),
                finishedAt: moment(-98_996_400), durationMinutes: 59, source: .dashboard, notes: nil),
        ],
        workoutExercises: [
            WorkoutExerciseRow(
                id: backupID(501), workout: backupID(401), exercise: backupID(101), sortOrder: 14,
                targetSets: 15, repRangeLow: 16, repRangeHigh: 17, restSeconds: 93, notes: "Heavy",
                supersetGroup: 18),
            WorkoutExerciseRow(
                id: backupID(502), workout: backupID(402), exercise: backupID(102), sortOrder: 19,
                targetSets: 20, repRangeLow: 21, repRangeHigh: 22, restSeconds: 94, notes: "Easy",
                supersetGroup: 23),
            WorkoutExerciseRow(
                id: backupID(503), workout: nil, exercise: nil, sortOrder: 24,
                targetSets: 25, repRangeLow: nil, repRangeHigh: nil, restSeconds: 26, notes: "",
                supersetGroup: nil),
        ],
        workoutSets: [
            WorkoutSetRow(
                id: backupID(601), workout: backupID(401), workoutExercise: backupID(501), rowOrder: 27,
                exercise: backupID(101), setIndex: 28, setType: .warmup, weightKg: 29.5, reps: 30,
                side: .left, durationMinutes: 31.25, speedKmh: 32.1, inclinePercent: 33.3,
                completedAt: moment(100.125), targetRestSeconds: 34, actualRestSeconds: 35),
            WorkoutSetRow(
                id: backupID(602), workout: backupID(402), workoutExercise: backupID(502), rowOrder: 36,
                exercise: backupID(102), setIndex: 37, setType: .drop, weightKg: 38.75, reps: 39,
                side: .right, durationMinutes: 40.5, speedKmh: 41.2, inclinePercent: 42.4,
                completedAt: moment(86_500), targetRestSeconds: 43, actualRestSeconds: 44),
            WorkoutSetRow(
                id: backupID(603), workout: nil, workoutExercise: nil, rowOrder: 45,
                exercise: nil, setIndex: 46, setType: .normal, weightKg: nil, reps: nil,
                side: nil, durationMinutes: nil, speedKmh: nil, inclinePercent: nil,
                completedAt: nil, targetRestSeconds: nil, actualRestSeconds: nil),
        ],
        bodyMetrics: [
            BodyMetricRow(id: backupID(701), measuredAt: moment(47), weightKg: 70.1, waistCm: 80.2),
            BodyMetricRow(id: backupID(702), measuredAt: moment(48), weightKg: 70.3, waistCm: 80.4),
            BodyMetricRow(id: backupID(703), measuredAt: moment(49), weightKg: 70.6, waistCm: nil),
        ])
}

/// The made-up backup with its unfinished workout finished, because a backup never holds an unfinished one.
func makeFinishedBackupData() -> BackupData {
    var data = makeBackupData()
    for index in data.workouts.indices where data.workouts[index].finishedAt == nil {
        data.workouts[index].finishedAt = data.workouts[index].startedAt.addingTimeInterval(60)
    }
    return data
}

/// A made-up backup file, under the name the app gives it.
struct MadeBackup {
    let name: String
    let bytes: Data
}

/// Made by another installation unless `install` says otherwise.
func makeBackupFile(
    _ data: BackupData, at date: Date, kind: BackupKind = .finished, install: String = "0123abcd"
) throws -> MadeBackup {
    MadeBackup(
        name: BackupName(date: date, workouts: data.workouts.count, kind: kind, install: install).fileName,
        bytes: try BackupFile.encode(data, createdAt: date, appVersion: "0.1.0", install: install).bytes)
}

/// The same as another version of the app might write it: spaced out, and with its rows in another order.
func makeBackupFileLaidOutDifferently(_ data: BackupData, at date: Date) throws -> MadeBackup {
    let normal = try makeBackupFile(data, at: date)
    let encoder = JSONEncoder()
    encoder.outputFormatting = .prettyPrinted
    encoder.dateEncodingStrategy = .custom { date, encoder in
        var container = encoder.singleValueContainer()
        try container.encode(BackupDate.text(date))
    }
    var data = data
    data.exercises.reverse()
    data.workoutSets.reverse()
    let body = try encoder.encode(data)
    var header = try BackupFile.read(normal.bytes).header
    header.checksum = SHA256.hash(data: body).map { String(format: "%02x", $0) }.joined()
    encoder.outputFormatting = []
    var bytes = Data(#"{"header":"#.utf8)
    bytes.append(try encoder.encode(header))
    bytes.append(Data(",\n\"data\":".utf8))
    bytes.append(body)
    bytes.append(Data("}".utf8))
    return MadeBackup(name: normal.name, bytes: bytes)
}

/// The made-up finished data with only its first workouts, and what belongs to them.
func makeBackupData(workouts: Int) -> BackupData {
    var data = makeFinishedBackupData()
    data.workouts = Array(data.workouts.prefix(workouts))
    let ids = Set(data.workouts.map(\.id))
    data.workoutExercises.removeAll { $0.workout.map { !ids.contains($0) } ?? false }
    data.workoutSets.removeAll { $0.workout.map { !ids.contains($0) } ?? false }
    return data
}
