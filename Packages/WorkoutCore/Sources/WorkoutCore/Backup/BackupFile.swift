import CryptoKit
import Foundation

/// What a backup file says about itself. It is the file's first line.
public struct BackupHeader: Codable, Equatable, Sendable {
    var format: String
    var version: Int
    public var createdAt: Date
    var appVersion, install: String
    public var counts: BackupCounts
    /// SHA-256 of the bytes of the data as they stand in the file.
    public var checksum: String
}

/// Why a file can't be restored.
public enum BackupFileError: Error, Equatable, Sendable {
    case notABackup, newerVersion, damaged

    public var message: String {
        switch self {
        case .notABackup: "This isn't a backup from this app."
        case .newerVersion: "This backup was made by a newer version of the app. Update the app first."
        case .damaged: "This backup is damaged."
        }
    }
}

/// A backup ready to be written.
public struct EncodedBackup: Sendable {
    public let bytes: Data
    public let header: BackupHeader
}

/// The backup file, which is plain JSON laid out so that the data can be cut out again byte for byte:
///
///     {"header":{…},
///     "data":{…}}
///
/// The checksum is of the bytes of `data` as they stand, never of data encoded again, so a later iOS or app
/// version that writes JSON differently can't make an old file look damaged. A version that changes this
/// format must keep reading every version before it.
public enum BackupFile {
    static let format = "workout-backup"
    /// Any new field, model or enum case raises this, because an older app would silently drop it. Every older
    /// version must stay readable, so a new field is optional, or gets a default when an older file is read.
    static let version = 1

    private static let opening = Data(#"{"header":"#.utf8)
    /// Never inside the header or a text value, because JSON writes a line break in a text as `\n`.
    private static let dataMark = Data("\n\"data\":".utf8)

    static func encode(
        _ data: BackupData, createdAt: Date, appVersion: String, install: String
    ) throws -> EncodedBackup {
        let data = data.sorted()
        let body = try encoder().encode(data)
        let header = BackupHeader(
            format: format, version: version, createdAt: createdAt, appVersion: appVersion,
            install: install, counts: data.counts, checksum: hash(body))
        var bytes = opening
        bytes.append(try encoder().encode(header))
        bytes.append(Data(",".utf8))
        bytes.append(dataMark)
        bytes.append(body)
        bytes.append(Data("}".utf8))
        return EncodedBackup(bytes: bytes, header: header)
    }

    /// The checksum a backup of `data` would have, to tell whether anything changed.
    static func checksum(of data: BackupData) throws -> String {
        hash(try encoder().encode(data.sorted()))
    }

    /// Reads and checks a whole file. Nothing is returned unless every check passes.
    static func read(_ bytes: Data) throws(BackupFileError) -> (header: BackupHeader, data: BackupData) {
        let mark = bytes.range(of: dataMark)
        // A file cut off before the data still has its header on the first line.
        let headerEnd = mark?.lowerBound ?? bytes.firstIndex(of: UInt8(ascii: "\n")) ?? bytes.endIndex
        let header = try header(in: bytes[..<headerEnd])

        // Only JSON's whitespace may follow the closing brace: anything else means the file was changed.
        guard let mark, let end = bytes[mark.upperBound...].lastIndex(of: UInt8(ascii: "}")),
              bytes[bytes.index(after: end)...].allSatisfy({ " \t\r\n".utf8.contains($0) })
        else { throw .damaged }
        let body = bytes[mark.upperBound..<end]
        // The decoder refuses numbers that aren't finite, so those are covered too.
        guard hash(body) == header.checksum,
              let data = try? decoder().decode(BackupData.self, from: body),
              data.counts == header.counts,
              data.linksAreSound
        else { throw .damaged }
        return (header, data)
    }

    /// The header from the file's start. Only the format and version are read first: a newer version's header
    /// may differ in everything else.
    private static func header(in start: Data) throws(BackupFileError) -> BackupHeader {
        struct Stamp: Decodable {
            let format: String
            let version: Int
        }
        guard start.starts(with: opening) else { throw .notABackup }
        var json = start.dropFirst(opening.count)
        if json.last == UInt8(ascii: ",") { json = json.dropLast() }

        guard let stamp = try? decoder().decode(Stamp.self, from: json), stamp.format == format else {
            throw .notABackup
        }
        guard stamp.version <= version else { throw .newerVersion }
        guard stamp.version == version, let header = try? decoder().decode(BackupHeader.self, from: json) else {
            throw .damaged
        }
        return header
    }

    private static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            guard date.timeIntervalSinceReferenceDate.isFinite else {
                throw EncodingError.invalidValue(
                    date, .init(codingPath: encoder.codingPath, debugDescription: "The date isn't a number."))
            }
            var container = encoder.singleValueContainer()
            try container.encode(BackupDate.text(date))
        }
        return encoder
    }

    private static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            guard let date = BackupDate.date(try container.decode(String.self)) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a date.")
            }
            return date
        }
        return decoder
    }

    /// Lowercase hex SHA-256.
    private static func hash(_ bytes: Data) -> String {
        SHA256.hash(data: bytes)
            .map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }
            .joined()
    }
}
