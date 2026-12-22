import Foundation
import Testing

@testable import PraiseLineup

/// Intent (PLS-1234's UI-launch part, "each launch gets a fresh data root ... a relaunch in one test keeps its root"): a launch that names a
/// new id starts empty, a launch that names the same id meets what the first one kept, and a new id removes the roots before it, folder and
/// suite, so a simulator keeps one root however many tests ran on it.
struct DataRootTests {
    private func support() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("data-root-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @Test func aNewIdStartsEmptyAndTheSameIdKeepsWhatItSaved() throws {
        let support = try support()
        defer { try? FileManager.default.removeItem(at: support) }
        let first = try #require(DataRoot.open(id: "keep-\(UUID().uuidString)", under: support))
        #expect(first.isNew)
        #expect(first.defaults.string(forKey: "appearance") == nil)
        first.defaults.set("Dark", forKey: "appearance")
        try Data("church".utf8).write(to: first.folder.appendingPathComponent("church.json"))
        defer { first.defaults.removePersistentDomain(forName: DataRoot.suiteName(for: first.id)) }

        let again = try #require(DataRoot.open(id: first.id, under: support))
        #expect(!again.isNew)
        #expect(again.defaults.string(forKey: "appearance") == "Dark")
        #expect(FileManager.default.fileExists(atPath: again.folder.appendingPathComponent("church.json").path))
    }

    @Test func aNewIdDoesNotMeetWhatTheRootBeforeItSaved() throws {
        let support = try support()
        defer { try? FileManager.default.removeItem(at: support) }
        let before = try #require(DataRoot.open(id: "before-\(UUID().uuidString)", under: support))
        before.defaults.set("Dark", forKey: "appearance")
        try Data("church".utf8).write(to: before.folder.appendingPathComponent("church.json"))

        let next = try #require(DataRoot.open(id: "next-\(UUID().uuidString)", under: support))
        defer { next.defaults.removePersistentDomain(forName: DataRoot.suiteName(for: next.id)) }
        #expect(next.isNew)
        #expect(next.defaults.string(forKey: "appearance") == nil, "a setting an earlier test chose reached the next launch")
        #expect(!FileManager.default.fileExists(atPath: before.folder.path), "the earlier root's folder stayed")
        #expect(before.defaults.string(forKey: "appearance") == nil, "the earlier root's suite stayed")
    }

    @Test(arguments: ["", "../escape", "a/b", String(repeating: "a", count: 65), "has space"])
    func anIdThatIsNoFolderNameOpensNoRoot(id: String) throws {
        let support = try support()
        defer { try? FileManager.default.removeItem(at: support) }
        #expect(DataRoot.open(id: id, under: support) == nil)
    }
}
