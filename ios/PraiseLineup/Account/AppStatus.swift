import Domain
import Foundation
import Observation
import os

// MARK: What the server sends (GET /app-status and the owner's /admin routes, PRD 6.1 H)

/// An app-wide announcement the owner posted: shown to everyone as a banner between `startsAt` and `endsAt`.
struct AnnouncementDTO: Codable, Hashable, Identifiable {
    var id: UUID
    var title: String
    var body: String
    var startsAt: Date
    var endsAt: Date?
}

/// A global feature switch. An app older than `minAppVersion` does not offer the feature.
struct FeatureSwitchDTO: Codable, Hashable {
    var key: String
    var enabled: Bool
    var minAppVersion: String?

    /// Off when either version cannot be read: a feature nobody can tell this app supports stays off.
    func isOffered(to version: AppVersion?) -> Bool {
        guard let minAppVersion else { return true }
        guard let version, let minimum = AppVersion(minAppVersion) else { return false }
        return version >= minimum
    }
}

/// The owner's own setting of one switch for one group; it beats the global switch.
struct GroupSwitchDTO: Codable, Hashable {
    var key: String
    var churchID: UUID
    var enabled: Bool
}

/// What the app reads at launch and each time it comes back.
struct AppStatusDTO: Decodable, Equatable {
    var announcements: [AnnouncementDTO]
    var maintenanceMessage: String?
    var minimumAppVersion: String?
    var flags: [FeatureSwitchDTO]
    var groupFlags: [GroupSwitchDTO]
}

struct NewAnnouncementBody: Encodable {
    var title: String
    var body: String
    var startsAt: Date?
    var endsAt: Date?
}
/// A missing value clears it on the server.
struct AdminConfigDTO: Codable, Hashable {
    var minAppVersion: String?
    var maintenanceMessage: String?
}
struct SwitchBody: Encodable {
    var enabled: Bool
    var minAppVersion: String?
}
struct GroupSwitchBody: Encodable { var enabled: Bool }
struct GroupOverrideDTO: Codable, Hashable {
    var churchID: UUID
    var enabled: Bool
}
struct AdminSwitchDTO: Codable, Hashable, Identifiable {
    var key: String
    var enabled: Bool
    var minAppVersion: String?
    var churches: [GroupOverrideDTO]
    var id: String { key }
}
struct GroupBlockBody: Encodable { var blocked: Bool }
struct GroupBlockDTO: Codable, Hashable {
    var churchID: UUID
    var blocked: Bool
}
/// Counts only: the server returns no group's songs, posts or members to the owner.
struct AdminStatsDTO: Codable, Hashable {
    var churches: Int
    var blockedChurches: Int
    var users: Int
    var activeChurchesThisWeek: Int
    var publishedLineups: Int
}

// MARK: Everyone: banners and switches

/// What the server says about the app as a whole: the announcement banner, the maintenance message and the feature switches.
/// Read at launch and each time the app comes back, while signed in. It also learns whether this account is the app owner, which
/// only decides whether Settings shows the admin row: the server checks again on every admin route.
@Observable
@MainActor
final class AppStatusModel {
    private let account: AccountModel
    private let defaults: UserDefaults
    private let now: () -> Date
    private let appVersion: AppVersion?
    /// Signing in and coming back to the app can each start a read, and the older answer can come last.
    @ObservationIgnored private var reads = ReadOrder()
    /// Switches a test launch turns on whatever the server says (`AppDependencies` sets it at start-up).
    var forcedOn: Set<String> = []

    private(set) var announcements: [AnnouncementDTO] = []
    private(set) var maintenanceMessage: String?
    private(set) var flags: [FeatureSwitchDTO] = []
    private(set) var groupFlags: [GroupSwitchDTO] = []
    /// The account the server last accepted on its admin routes, kept so Settings shows the row offline.
    private(set) var ownerID: UUID?
    private var dismissed: [String]

    private static let ownerKey = "plAppOwnerAccount"
    private static let dismissedKey = "plDismissedAnnouncements"
    private static let switchesKey = "plLastKnownSwitches"

    /// The switch values kept on the phone, so a feature behind a switch behaves the same offline as at the last read.
    private struct KeptSwitches: Codable {
        var flags: [FeatureSwitchDTO]
        var groupFlags: [GroupSwitchDTO]
    }

    /// `appVersion` nil is this app's own version, the one every request names to the server.
    init(account: AccountModel, defaults: UserDefaults = DataRoot.defaults, now: @escaping () -> Date = Date.init, appVersion: String? = nil) {
        self.account = account
        self.defaults = defaults
        self.now = now
        self.appVersion = (appVersion ?? account.api.appVersion).flatMap(AppVersion.init)
        ownerID = defaults.string(forKey: Self.ownerKey).flatMap(UUID.init(uuidString:))
        dismissed = defaults.stringArray(forKey: Self.dismissedKey) ?? []
        if let data = defaults.data(forKey: Self.switchesKey), let kept = try? JSONDecoder().decode(KeptSwitches.self, from: data) {
            flags = kept.flags
            groupFlags = kept.groupFlags
        }
    }

    /// True when the signed-in account is the app owner.
    var isOwner: Bool { ownerID != nil && ownerID == account.snapshot?.user.id }

    /// The announcements running now that this person has not closed, newest first.
    var visibleAnnouncements: [AnnouncementDTO] {
        let at = now()
        return announcements.filter { !dismissed.contains($0.id.uuidString) && $0.startsAt <= at && ($0.endsAt.map { $0 > at } ?? true) }
    }

    func dismiss(_ announcement: AnnouncementDTO) {
        guard !dismissed.contains(announcement.id.uuidString) else { return }
        // Only announcements still running matter; older ids can go.
        let running = Set(announcements.map(\.id.uuidString))
        dismissed = dismissed.filter(running.contains) + [announcement.id.uuidString]
        defaults.set(dismissed, forKey: Self.dismissedKey)
    }

    /// A feature switch for the open group: the owner's setting for that group, else the global switch, else `fallback`
    /// (a switch the owner never made). Every new, large or risky feature reads its switch here with the default `fallback: false`,
    /// so it is off until the owner turns it on, for their own group first. The last values read are kept on the phone and used
    /// offline; a sign-in that has not read yet, a signed-out person and a server without the route all read off.
    /// The minimum version comes before the group's setting: the owner turns a feature on for their own group first, where a phone with an
    /// older app would otherwise show it unfinished. It is checked here, not when the answer is read, so an update takes effect offline.
    /// Stage mode's existing behaviour is never put behind a switch.
    func isEnabled(_ key: String, in groupID: UUID? = nil, fallback: Bool = false) -> Bool {
        if forcedOn.contains(key) { return true }
        let global = flags.first { $0.key == key }
        if let global, !global.isOffered(to: appVersion) { return false }
        if let groupID, let own = groupFlags.first(where: { $0.key == key && $0.churchID == groupID }) { return own.enabled }
        return global?.enabled ?? fallback
    }

    /// Whether the session that started a read still holds: the same person is signed in. When it does not, the answer is dropped
    /// (a sign-out clears what is kept; another person's own read writes theirs).
    private func stillSignedIn(as me: UUID) -> Bool {
        if account.isSignedIn, account.session.user == me { return true }
        if !account.isSignedIn { clear() }
        return false
    }

    /// Reads the status. Offline or on a failure the last answer stays; a server that does not know the route (404) or a sign-out clears it.
    /// An answer that arrives after the session that asked has ended is dropped, so a signed-out phone keeps nothing from it.
    func refresh() async {
        guard account.isSignedIn, let me = account.snapshot?.user.id else {
            clear()
            return
        }
        let api = account.api
        do {
            let asked = reads.ask()
            let status: AppStatusDTO = try await api.value(.get, "app-status")
            guard stillSignedIn(as: me) else { return }
            if reads.keep(.status, asked: asked) {
                announcements = status.announcements
                maintenanceMessage = status.maintenanceMessage
                flags = status.flags
                groupFlags = status.groupFlags
                keepSwitches()
            }
        } catch let error as APIError where error.isNotFound {
            guard stillSignedIn(as: me) else { return }
            clearStatus()
        } catch {
            guard stillSignedIn(as: me) else { return }
        }
        do {
            let _: AdminConfigDTO = try await api.value(.get, "admin/config")
            guard stillSignedIn(as: me) else { return }
            setOwner(me)
        } catch let error as APIError where error.isNotFound {
            guard stillSignedIn(as: me) else { return }
            if ownerID == me { setOwner(nil) }
        } catch {
            // Also how a read that outlived its sign-in ends, and a signed-out phone is cleared then.
            guard stillSignedIn(as: me) else { return }
        }
    }

    private func setOwner(_ id: UUID?) {
        ownerID = id
        defaults.set(id?.uuidString, forKey: Self.ownerKey)
    }

    private func clearStatus() {
        announcements = []
        maintenanceMessage = nil
        flags = []
        groupFlags = []
        keepSwitches()
    }

    private func keepSwitches() {
        if flags.isEmpty && groupFlags.isEmpty {
            defaults.removeObject(forKey: Self.switchesKey)
        } else {
            do {
                defaults.set(try JSONEncoder().encode(KeptSwitches(flags: flags, groupFlags: groupFlags)), forKey: Self.switchesKey)
            } catch {
                PLLog.account.error("The kept switches could not be encoded, so they were not saved: \(PLLog.describe(error), privacy: .public)")
            }
        }
    }

    private func clear() {
        clearStatus()
        if ownerID != nil { setOwner(nil) }
    }

    /// This device is erased (`DeviceErase`): no switch, owner or closed announcement is kept, as on a new install, so an announcement
    /// still running shows again after the next sign-in.
    func forget() {
        clear()
        dismissed = []
        for key in [Self.ownerKey, Self.dismissedKey, Self.switchesKey] { defaults.removeObject(forKey: key) }
    }
}

// MARK: The owner

/// The owner's admin screen: announcements, the maintenance message and minimum version, feature switches, blocked groups and counts.
/// Every call goes to `/admin/...`; the server answers 404 to anyone but the owner.
@Observable
@MainActor
final class OwnerAdminModel {
    private let api: APIClient
    private(set) var announcements: [AnnouncementDTO] = []
    private(set) var config = AdminConfigDTO()
    private(set) var switches: [AdminSwitchDTO] = []
    private(set) var stats: AdminStatsDTO?
    /// The licensed catalog, ended licences included (PLS-310). nil while the server has no catalog route: the section then stays away.
    private(set) var catalog: [AdminCatalogSongDTO]?
    /// The minimum `app-status` says the server applies, which can be its own stricter one rather than `config.minAppVersion`.
    private(set) var serverMinimum: String?
    /// Whether the page knows what the server holds. An empty `config` or nil `stats` means nothing until this says `.read`.
    private(set) var configState = ReadState.reading
    private(set) var statsState = ReadState.reading
    private(set) var busy = false
    var failure: String?

    enum ReadState: Equatable {
        case reading, read, failed
        enum Outcome { case answered, failed }

        /// A failed read after a good one keeps `.read`: the value shown is still what the server held.
        func after(_ outcome: Outcome) -> ReadState {
            switch outcome {
            case .answered: .read
            case .failed: self == .read ? .read : .failed
            }
        }
    }

    init(api: APIClient) { self.api = api }

    /// Reads everything the screen shows. A part that fails keeps its last value and sets `failure`.
    func load() async {
        failure = nil
        if let a: [AnnouncementDTO] = await attempt("admin/announcements") { announcements = a }
        if let c: AdminConfigDTO = await attempt("admin/config") {
            config = c
            configState = configState.after(.answered)
        } else {
            configState = configState.after(.failed)
        }
        // A failed read hides the row: an old value beside a fresh saved one would name the wrong minimum.
        if let s: AppStatusDTO = await attempt("app-status") { serverMinimum = s.minimumAppVersion } else { serverMinimum = nil }
        if let f: [AdminSwitchDTO] = await attempt("admin/flags") { switches = f }
        if let s: AdminStatsDTO = await attempt("admin/stats") {
            stats = s
            statsState = statsState.after(.answered)
        } else {
            statsState = statsState.after(.failed)
        }
        await loadCatalog()
    }

    /// A server from before the catalog answers 404, which is no failure: the page then shows no catalog section.
    private func loadCatalog() async {
        do { catalog = try await api.value(.get, "admin/catalog/songs") } catch let error as APIError where error.isNotFound { catalog = nil } catch {
            failure = (error as? APIError)?.message ?? error.localizedDescription
        }
    }

    private func attempt<T: Decodable>(_ path: String) async -> T? {
        do { return try await api.value(.get, path) } catch {
            failure = (error as? APIError)?.message ?? error.localizedDescription
            return nil
        }
    }

    /// Runs one change, then reads again what it changed. True when the server took it.
    private func change(_ work: () async throws -> Void) async -> Bool {
        busy = true
        failure = nil
        defer { busy = false }
        do {
            try await work()
            await load()
            return true
        } catch {
            failure = (error as? APIError)?.message ?? error.localizedDescription
            return false
        }
    }

    /// Posts an announcement that shows from now for `days` days, or until it is removed.
    @discardableResult
    func post(title: String, text: String, days: Int?) async -> Bool {
        let start = Date()
        let end = days.map { start.addingTimeInterval(TimeInterval($0) * 86_400) }
        return await change {
            let _: AnnouncementDTO = try await self.api.value(
                .post, "admin/announcements", body: NewAnnouncementBody(title: title, body: text, startsAt: start, endsAt: end))
        }
    }

    @discardableResult
    func remove(_ announcement: AnnouncementDTO) async -> Bool {
        await change { try await self.api.run(.delete, "admin/announcements/\(announcement.id.uuidString)") }
    }

    /// An empty version or message clears it. Both fields are sent together, so nothing is saved until the page has read what the server
    /// holds: a failed read leaves the fields empty, and saving them would clear the other value.
    @discardableResult
    func saveConfig(minAppVersion: String, maintenanceMessage: String) async -> Bool {
        guard configState == .read else { return false }
        let version = minAppVersion.trimmingCharacters(in: .whitespaces)
        let message = maintenanceMessage.trimmingCharacters(in: .whitespaces)
        let versionToSend = version.isEmpty ? nil : version
        let messageToSend = message.isEmpty ? nil : message
        return await change {
            let _: AdminConfigDTO = try await self.api.value(
                .put, "admin/config", body: AdminConfigDTO(minAppVersion: versionToSend, maintenanceMessage: messageToSend))
        }
    }

    @discardableResult
    func setSwitch(_ key: String, enabled: Bool, minAppVersion: String?) async -> Bool {
        await change {
            let _: AdminSwitchDTO = try await self.api.value(.put, "admin/flags/\(key)", body: SwitchBody(enabled: enabled, minAppVersion: minAppVersion))
        }
    }

    @discardableResult
    func deleteSwitch(_ key: String) async -> Bool { await change { try await self.api.run(.delete, "admin/flags/\(key)") } }

    @discardableResult
    func setSwitch(_ key: String, in group: UUID, enabled: Bool) async -> Bool {
        await change {
            let _: AdminSwitchDTO = try await self.api.value(.put, "admin/flags/\(key)/churches/\(group.uuidString)", body: GroupSwitchBody(enabled: enabled))
        }
    }

    /// Takes a group's own setting away, so the global switch applies to it again.
    @discardableResult
    func clearSwitch(_ key: String, in group: UUID) async -> Bool {
        await change { try await self.api.run(.delete, "admin/flags/\(key)/churches/\(group.uuidString)") }
    }

    @discardableResult
    func setBlocked(_ group: UUID, blocked: Bool) async -> Bool {
        await change {
            let _: GroupBlockDTO = try await self.api.value(.put, "admin/churches/\(group.uuidString)/block", body: GroupBlockBody(blocked: blocked))
        }
    }

    /// Adds a song to the licensed catalog. Churches are offered it from now while the catalog's switch is on for them.
    @discardableResult
    func addCatalogSong(_ body: CatalogSongBody) async -> Bool {
        await change { let _: AdminCatalogSongDTO = try await self.api.value(.post, "admin/catalog/songs", body: body) }
    }

    /// Ends a catalog song's licence at `now`: it leaves every church's Library, and a setlist that holds it keeps it.
    @discardableResult
    func endLicence(of song: AdminCatalogSongDTO, at now: Date = Date()) async -> Bool {
        var body = CatalogSongBody(song)
        body.licensedUntil = now
        return await change { let _: AdminCatalogSongDTO = try await self.api.value(.put, "admin/catalog/songs/\(song.id.uuidString)", body: body) }
    }

    /// Takes a song out of the catalog. The server refuses while a setlist holds it; ending its licence is the way then.
    @discardableResult
    func removeCatalogSong(_ song: AdminCatalogSongDTO) async -> Bool {
        await change { try await self.api.run(.delete, "admin/catalog/songs/\(song.id.uuidString)") }
    }

    /// A switch key the server accepts: 1 to 64 lowercase letters, digits and `_ . -`.
    static func isValidSwitchKey(_ key: String) -> Bool {
        (1...64).contains(key.count) && key.allSatisfy { $0.isASCII && ($0.isLowercase || $0.isNumber || "_.-".contains($0)) }
    }
}
