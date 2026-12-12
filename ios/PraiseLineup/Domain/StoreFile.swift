import Foundation
import os

/// Reads `church.json` at launch so that a file this build cannot read is never written over (issue #1181). Before, any failure started an
/// empty store, and its first save replaced the person's songs, marks and settings with nothing, leaving no trace of why.
enum StoreFile {
    enum Load {
        /// No file yet: a new store.
        case missing
        case read(ChurchState)
        /// The bytes did not decode, and now sit at this name in the same folder, so a new store may save to `church.json`.
        case keptAside(URL)
        /// The file is there but could not be read, or could not be moved aside: it stays as it is and nothing may write it this launch.
        case leftInPlace
    }

    /// Kept copies are named `church-unreadable-<UTC time>.json`; Start over deletes them with the rest (`ChurchStore.eraseFiles`).
    static let keptPrefix = "church-unreadable-"

    static let log = Logger(subsystem: "com.rojcarranza.praiselineup", category: "store")

    static func load(_ file: URL, now: Date = Date(), files: FileManager = .default) -> Load {
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return .missing
        } catch {
            // Not proven broken, so not moved: a protected file read before the phone's first unlock can fail this way and read at the next launch.
            log.error("church.json could not be read; left in place, nothing saved this launch: \(error.localizedDescription, privacy: .public)")
            return .leftInPlace
        }
        do {
            return .read(try JSONDecoder().decode(ChurchState.self, from: data))
        } catch {
            let reason = describe(error)
            guard let kept = keepAside(file, now: now, files: files) else {
                log.fault("church.json could not be decoded (\(reason, privacy: .public)) nor moved aside; left in place, nothing saved this launch")
                return .leftInPlace
            }
            log.fault("church.json could not be decoded (\(reason, privacy: .public)); kept as \(kept.lastPathComponent, privacy: .public), a new store starts")
            return .keptAside(kept)
        }
    }

    /// The kept copies in the folder of `file`, by name, which sorts them oldest first.
    static func keptCopies(beside file: URL, files: FileManager = .default) -> [URL] {
        let folder = file.deletingLastPathComponent()
        let names = (try? files.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.filter { $0.hasPrefix(keptPrefix) && $0.hasSuffix(".json") }.sorted().map { folder.appendingPathComponent($0) }
    }

    /// Which field failed and why, such as `typeMismatch at prefs.hymn-1.capo: Expected to decode Int but found a string instead.`
    /// It is logged as public so it can be read from a device's logs: the path holds key names and song or group ids, and Foundation's
    /// descriptions name types and enum values, not the words of a song or a person's name.
    static func describe(_ error: Error) -> String {
        guard let error = error as? DecodingError else { return error.localizedDescription }
        let kind: String
        let context: DecodingError.Context
        switch error {
        case .typeMismatch(_, let c): (kind, context) = ("typeMismatch", c)
        case .valueNotFound(_, let c): (kind, context) = ("valueNotFound", c)
        case .keyNotFound(let key, let c): (kind, context) = ("keyNotFound \(key.stringValue)", c)
        case .dataCorrupted(let c): (kind, context) = ("dataCorrupted", c)
        @unknown default: return String(describing: error)
        }
        let keys = context.codingPath.map(\.stringValue)
        let place = keys.isEmpty ? "the top level" : keys.joined(separator: ".")
        return "\(kind) at \(place): \(context.debugDescription)"
    }

    /// Moves the file to the first free kept name for this second; nil when it cannot be moved.
    private static func keepAside(_ file: URL, now: Date, files: FileManager) -> URL? {
        let stamp = now.ISO8601Format(.init(dateSeparator: .omitted, timeSeparator: .omitted))
        let folder = file.deletingLastPathComponent()
        for n in 1...100 {
            let kept = folder.appendingPathComponent("\(keptPrefix)\(stamp)\(n == 1 ? "" : "-\(n)").json")
            do {
                try files.moveItem(at: file, to: kept)
                return kept
            } catch let error as CocoaError where error.code == .fileWriteFileExists {
                continue
            } catch {
                log.error("church.json could not be moved to \(kept.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
                return nil
            }
        }
        return nil
    }
}
