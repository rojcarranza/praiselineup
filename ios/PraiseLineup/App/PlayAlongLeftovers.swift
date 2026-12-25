import Domain
import Foundation

/// The Play along tool (PLS-890) is gone; this clears what it left on a phone: the copies of the person's recordings and the name of the last one.
/// Runs once per phone, so the folder is never looked at again.
enum PlayAlongLeftovers {
    private static let doneKey = "playAlongLeftoversRemoved"

    static func removeOnce(base: URL? = Store.defaultDirectory, defaults: UserDefaults = DataRoot.defaults) {
        guard !defaults.bool(forKey: doneKey) else { return }
        if let base { try? FileManager.default.removeItem(at: base.appendingPathComponent("Audio", isDirectory: true)) }
        defaults.removeObject(forKey: "playerFile")
        defaults.set(true, forKey: doneKey)
    }
}
