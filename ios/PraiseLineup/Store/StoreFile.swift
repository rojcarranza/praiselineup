import Domain
import Foundation
import os

/// Reads `church.json` at launch so that a file this build cannot read is never written over (issue #1181). Before, any failure started an
/// empty store, and its first save replaced the person's songs, marks and settings with nothing, leaving no trace of why.
enum StoreFile {
    enum Load {
        /// No file yet: a new store.
        case missing
        case read(SavedState)
        /// The bytes did not decode, and now sit at this name in the same folder, so a new store may save to `church.json`.
        case keptAside(URL)
        /// The file is there but could not be read, or could not be moved aside: it stays as it is and nothing may write it this launch.
        case leftInPlace
    }

    /// Kept copies are named `church-unreadable-<UTC time>.json`; Start over deletes them with the rest (`Store.eraseFiles`).
    static let keptPrefix = "church-unreadable-"

    static let log = PLLog.store

    /// The file a store in `folder` keeps; nil for a store with no folder, which saves nothing.
    static func url(in folder: URL?) -> URL? { folder?.appendingPathComponent("church.json") }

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
            return .read(try JSONDecoder().decode(SavedState.self, from: data))
        } catch {
            let reason = PLLog.describe(error)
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
