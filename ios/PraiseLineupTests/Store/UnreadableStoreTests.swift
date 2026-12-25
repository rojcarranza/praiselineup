import Foundation
import OSLog
import Testing

@testable import Domain
@testable import PraiseLineup

/// Intent (issue #1181): a `church.json` this build cannot decode or read is kept as it was and the failure is logged, instead of an empty
/// store replacing it at the first save; a readable store loads as before; and Start over deletes what was kept, as VISION.md says it leaves
/// none of the person's songs, choices or marks on the device. Each store file here is one the app wrote itself, then damaged the way the
/// issue names: a field whose type changed, or a write cut short.
@MainActor
@Suite(.serialized)
final class UnreadableStoreTests {
    private let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pl-unreadable-\(UUID().uuidString)", isDirectory: true)
    private let suite = "pl-unreadable-\(UUID().uuidString)"
    private var file: URL { dir.appendingPathComponent("church.json") }
    private var folder: [String] { ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).sorted() }

    deinit {
        try? FileManager.default.removeItem(at: dir)
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    private func store() -> Store { Store(directory: dir, listenDefaults: UserDefaults(suiteName: suite)!) }

    private static let ownSong = Song(
        id: "mine-1", title: "Amazing Grace", artist: "John Newton", key: "G", time: "3/4", bpm: 72,
        chordPro: "{start_of_verse: Verse 1}\nA[G]mazing grace, how [C]sweet the [G]sound\n{end_of_verse}")

    /// The bytes of a store the app saved: a Just me player with a song of their own, played with a capo.
    private func savedStore() throws -> Data {
        let store = store()
        store.startJustMe()
        #expect(store.add(Self.ownSong))
        store.update("mine-1") { $0.capo = 2 }
        return try Data(contentsOf: file)
    }

    enum Damage: CaseIterable {
        /// The song's tempo saved as text, as a build that changed the field's type would write it.
        case retyped
        /// The first half of the file, as a write cut short leaves it.
        case cutShort

        func apply(to saved: Data) throws -> Data {
            switch self {
            case .retyped:
                let text = String(decoding: saved, as: UTF8.self)
                let changed = text.replacingOccurrences(of: #""bpm":72"#, with: #""bpm":"72""#)
                try #require(changed != text, "the saved store has no tempo to retype")
                return Data(changed.utf8)
            case .cutShort:
                return saved.prefix(saved.count / 2)
            }
        }
    }

    private func writeDamaged(_ damage: Damage) throws -> Data {
        let broken = try damage.apply(to: savedStore())
        try broken.write(to: file)
        return broken
    }

    @Test(arguments: Damage.allCases)
    func anUndecodableStoreIsKeptAsItWasWhenTheNewOneSaves(_ damage: Damage) throws {
        let broken = try writeDamaged(damage)
        let store = store()
        #expect(store.state.customSongs.isEmpty, "the store that did not decode starts new")
        store.startJustMe()
        let others = folder.filter { $0 != "church.json" }
        try #require(others.count == 1, "one copy kept beside church.json, found \(folder)")
        #expect(try Data(contentsOf: dir.appendingPathComponent(others[0])) == broken, "the kept copy holds the original bytes")
        #expect(try JSONDecoder().decode(SavedState.self, from: Data(contentsOf: file)).justMe == true, "the new store saved to church.json")
    }

    @Test func theFailureIsLoggedWithTheKeptName() throws {
        _ = try writeDamaged(.cutShort)
        let since = Date().addingTimeInterval(-1)
        _ = store()
        let kept = try #require(folder.first { $0 != "church.json" })
        let log = try OSLogStore(scope: .currentProcessIdentifier)
        let lines = try log.getEntries(
            at: log.position(date: since),
            matching: NSPredicate(format: "subsystem == %@ AND category == %@", "com.rojcarranza.praiselineup", "store")
        )
        .compactMap { ($0 as? OSLogEntryLog)?.composedMessage }
        #expect(lines.contains { $0.contains("could not be decoded") && $0.contains(kept) }, "logged: \(lines)")
    }

    @Test func aStoreThatCannotBeReadIsLeftAsItWas() throws {
        let saved = try savedStore()
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        let store = store()
        store.startJustMe()
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        #expect(try Data(contentsOf: file) == saved, "no save replaced the file it could not read")
        #expect(folder == ["church.json"], "and nothing was moved")
    }

    @Test func aReadableStoreLoadsWithNothingKeptAside() throws {
        _ = try savedStore()
        let store = store()
        #expect(store.state.customSongs.map(\.id) == ["mine-1"])
        #expect(store.prefs("mine-1").capo == 2)
        #expect(folder == ["church.json"])
    }

    @Test func startOverDeletesTheKeptCopy() throws {
        _ = try writeDamaged(.retyped)
        let store = store()
        store.startJustMe()
        try #require(folder.count == 2, "a copy was kept to delete")
        store.wipe()
        #expect(folder == ["church.json"])
    }

    @Test func startOverErasesAStoreLeftInPlace() throws {
        _ = try savedStore()
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        let store = store()
        store.wipe()
        // A save over a file keeps that file's permissions, so the file is made readable before it is read, however it was erased.
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        let erased = try JSONDecoder().decode(SavedState.self, from: Data(contentsOf: file))
        #expect(erased.customSongs.isEmpty, "the person's songs are gone from the device")
        #expect(!erased.justMe)
    }
}
