import Foundation

/// A small disk that is really filled, for a run by hand: PL_FULL_DISK names its folder, and the phones are kept there. Without it a refused new
/// file stands in for a phone with no free space. A delete on it frees what the file held, as on a phone.
enum FullDisk {
    static let folder = ProcessInfo.processInfo.environment["PL_FULL_DISK"].map { URL(fileURLWithPath: $0, isDirectory: true) }
    private static var filler: URL { folder!.appendingPathComponent("filler", isDirectory: true) }

    /// Writes until the disk refuses the smallest block, or takes that away again.
    static func fill(_ full: Bool) {
        guard full else {
            try? FileManager.default.removeItem(at: filler)
            sync()
            return
        }
        try? FileManager.default.createDirectory(at: filler, withIntermediateDirectories: true)
        for size in [1 << 20, 1 << 16, 1 << 12] {
            // The disk gives room back a moment after a file is written, so it is full once two rounds in a row fit nothing.
            var refusals = 0
            while refusals < 2 {
                let file = filler.appendingPathComponent(UUID().uuidString)
                if (try? Data(count: size).write(to: file)) == nil {
                    try? FileManager.default.removeItem(at: file)
                    refusals += 1
                    sync()
                } else {
                    refusals = 0
                }
            }
        }
        let probe = folder!.appendingPathComponent("probe")
        precondition((try? Data(count: 1 << 14).write(to: probe, options: .atomic)) == nil, "the disk still takes a new file")
    }
}
