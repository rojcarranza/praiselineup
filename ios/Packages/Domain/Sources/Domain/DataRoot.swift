import Foundation

/// Where one launch keeps everything it saves: a folder and a UserDefaults suite of its own. A launch with `-plDataRoot <id>` (Debug and Speed
/// builds, `PL_SPEED`; the UI tests start every test this way, `UITestCase.launch`) starts on an empty root, so nothing an earlier test chose or saved on
/// the simulator reaches it, and a launch with the same id meets what the first one kept. A launch with no id keeps its data where the
/// person's app does: `UserDefaults.standard` and the Application Support folder.
///
/// Everything that reads the app's saved choices takes `DataRoot.defaults` and `DataRoot.folder` instead of the standard ones, so no list
/// of the keys to forget exists to fall behind the keys the app adds. The launch's own root (`DataRoot.current`) is in `Account/LaunchDataRoot.swift`:
/// it depends on the app's build settings, which the Domain package does not see.
public struct DataRoot: Sendable {
    public let id: String
    /// The folder the root's files live in; made empty on the first launch of an id.
    public let folder: URL
    /// True when this launch made the folder: nothing was kept before it.
    public let isNew: Bool

    private static let rootsFolder = "PraiseLineupTestRoots"
    private static let suitePrefix = "com.rojcarranza.praiselineup.test."

    public static func suiteName(for id: String) -> String { suitePrefix + id }

    /// The root named `id` under `support`: made empty when no launch made it before, kept when one did. Nil for an id that is no name
    /// of a folder. Opening a new id removes the roots before it.
    public static func open(id: String, under support: URL) -> DataRoot? {
        guard id.wholeMatch(of: /[A-Za-z0-9-]{1,64}/) != nil else { return nil }
        let roots = support.appendingPathComponent(rootsFolder, isDirectory: true)
        let folder = roots.appendingPathComponent(id, isDirectory: true)
        let isNew = !FileManager.default.fileExists(atPath: folder.path)
        if isNew { removeOtherRoots(in: roots, keeping: id) }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return DataRoot(id: id, folder: folder, isNew: isNew)
    }

    /// The suite of a root, made fresh: nothing in it before the first launch of an id.
    public var suite: UserDefaults { UserDefaults(suiteName: Self.suiteName(for: id)) ?? .standard }

    /// A new root replaces the ones before it, so a simulator that runs a suite does not keep one folder and suite for each test. Only one
    /// test runs on a simulator at a time, and a relaunch within a test names the same id.
    private static func removeOtherRoots(in roots: URL, keeping id: String) {
        let others = (try? FileManager.default.contentsOfDirectory(at: roots, includingPropertiesForKeys: nil)) ?? []
        for other in others where other.lastPathComponent != id {
            UserDefaults(suiteName: suiteName(for: other.lastPathComponent))?.removePersistentDomain(forName: suiteName(for: other.lastPathComponent))
            try? FileManager.default.removeItem(at: other)
        }
    }
}
