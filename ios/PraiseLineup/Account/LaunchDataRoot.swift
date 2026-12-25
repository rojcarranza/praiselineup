import Domain
import Foundation

extension DataRoot {
    /// The root of this launch; nil in a Release build without `PL_SPEED` (the speed stage's optimized build keeps it, as it keeps the
    /// seeds), and in a launch that names none.
    static let current: DataRoot? = {
        #if DEBUG || PL_SPEED
            guard let id = UserDefaults.standard.string(forKey: "plDataRoot"),
                let support = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            else { return nil }
            return open(id: id, under: support)
        #else
            return nil
        #endif
    }()

    /// The defaults the app's saved choices live in. A suite's own search list still reads launch arguments (`-appearance Dark`).
    nonisolated(unsafe) static let defaults: UserDefaults = current?.suite ?? .standard

    /// The folder the church file and the files beside it live in, or nil when the Application Support folder cannot be made.
    static let directory: URL? =
        current?.folder
        ?? (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("PraiseLineup", isDirectory: true))
}
