import Foundation

/// A folder of the test's own, removed when the test ends. A file is written into it under any name.
struct Scratch: ~Copyable {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("pl-content-\(UUID().uuidString)", isDirectory: true)

    init() throws { try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: root) }

    @discardableResult
    func write(_ data: Data, named name: String, in folder: URL? = nil) throws -> URL {
        let dir = folder ?? root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    func folder(_ name: String) throws -> URL {
        let url = root.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
