import Foundation

/// Every moment a way out can be cut short: just before the app deletes, moves or forgets something, and between two writes of the store's file,
/// seen where the app's code asks macOS for it. Any other file the app writes between two of them is already there at the second.
@MainActor
enum Moments {
    /// Called at each moment while it is set. What it does itself is no moment.
    static var seen: (() -> Void)? {
        didSet { _ = watching }
    }
    /// The store's file as it stood when `Store.save` last looked for it. Each write makes a new one.
    private static var storeFile: Int?

    private static let watching: Void = {
        swap(FileManager.self, #selector(FileManager.removeItem(at:)), #selector(FileManager.watchedRemoveItem(at:)))
        swap(FileManager.self, #selector(FileManager.moveItem(at:to:)), #selector(FileManager.watchedMoveItem(at:to:)))
        swap(UserDefaults.self, #selector(UserDefaults.removeObject(forKey:)), #selector(UserDefaults.watchedRemoveObject(forKey:)))
        swap(
            UserDefaults.self, #selector(UserDefaults.set(_:forKey:) as (UserDefaults) -> (Any?, String) -> Void),
            #selector(UserDefaults.watchedSet(_:forKey:)))
        // `Store.save` asks this just before it writes.
        swap(
            FileManager.self, #selector(FileManager.fileExists(atPath:) as (FileManager) -> (String) -> Bool),
            #selector(FileManager.watchedFileExists(atPath:)))
        swap(URLCache.self, #selector(URLCache.removeAllCachedResponses), #selector(URLCache.watchedRemoveAllCachedResponses))
    }()

    private static func swap(_ type: AnyClass, _ old: Selector, _ new: Selector) {
        method_exchangeImplementations(class_getInstanceMethod(type, old)!, class_getInstanceMethod(type, new)!)
    }

    nonisolated static func passBeforeWrite(of path: String) {
        guard path.hasSuffix("/church.json"), Thread.isMainThread else { return }
        let file = (try? FileManager.default.attributesOfItem(atPath: path))?[.systemFileNumber] as? Int
        let isNew = MainActor.assumeIsolated {
            guard seen != nil, file != storeFile else { return false }
            storeFile = file
            return true
        }
        if isNew { pass() }
    }

    nonisolated static func pass() {
        guard Thread.isMainThread else { return }
        MainActor.assumeIsolated {
            guard let seen else { return }
            Moments.seen = nil
            seen()
            Moments.seen = seen
        }
    }
}

extension FileManager {
    @objc fileprivate func watchedRemoveItem(at url: URL) throws {
        Moments.pass()
        try watchedRemoveItem(at: url)
    }
    @objc fileprivate func watchedMoveItem(at url: URL, to new: URL) throws {
        Moments.pass()
        try watchedMoveItem(at: url, to: new)
    }
    @objc fileprivate func watchedFileExists(atPath path: String) -> Bool {
        Moments.passBeforeWrite(of: path)
        return watchedFileExists(atPath: path)
    }
}
extension UserDefaults {
    @objc fileprivate func watchedRemoveObject(forKey key: String) {
        Moments.pass()
        watchedRemoveObject(forKey: key)
    }
    @objc fileprivate func watchedSet(_ value: Any?, forKey key: String) {
        Moments.pass()
        watchedSet(value, forKey: key)
    }
}
extension URLCache {
    @objc fileprivate func watchedRemoveAllCachedResponses() {
        Moments.pass()
        watchedRemoveAllCachedResponses()
    }
}
