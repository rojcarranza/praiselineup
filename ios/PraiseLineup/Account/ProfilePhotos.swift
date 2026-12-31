import Domain
import Foundation
import Observation
import UIKit
import os

/// Profile photos (PLS-569, piece 3): the picture each person in the open group has, kept on this phone.
///
/// The member list says which version of a member's picture exists (`photoVersion`); this phone downloads a version once, keeps it in
/// its own folder and shows it offline. A screen that knows a member's account asks by account, so two members who share a name each show
/// their own picture (PLS-587); a name alone finds one only when exactly one member has it. Anyone without a picture, a person without the
/// app and a teammate this person blocked (the server leaves the version out for them) show initials.
@Observable
@MainActor
final class ProfilePhotos {
    private let store: Store
    private let client: APIClient
    private let directory: URL?
    /// What is held in memory: the version each picture is, and the picture.
    @ObservationIgnored private var held: [UUID: (version: Int, image: UIImage)] = [:]
    /// Counts every picture saved or dropped, so a view that drew a name's initials draws the picture once it arrives.
    private var revision = 0
    /// The downloads running now, one pass after another, so the caller is never held up by them.
    @ObservationIgnored private var downloads: Task<Void, Never>?
    /// Counts every erase, so a download that lands after one keeps nothing.
    @ObservationIgnored private var generation = 0

    nonisolated static let defaultDirectory: URL? = Store.defaultDirectory?.appendingPathComponent("ProfilePhotos", isDirectory: true)

    init(store: Store, client: APIClient, directory: URL? = ProfilePhotos.defaultDirectory) {
        self.store = store
        self.client = client
        self.directory = directory
    }

    // MARK: What to show

    /// The picture of an account at a version, from memory or the phone's folder; nil when this phone has not got that version.
    func image(of userID: UUID, version: Int) -> UIImage? {
        _ = revision
        if let hit = held[userID], hit.version == version { return hit.image }
        guard let data = try? Data(contentsOf: file(userID, version)), let image = UIImage(data: data) else { return nil }
        held[userID] = (version, image)
        return image
    }

    /// The picture for an account, at the version the member list (or, for this person, the account) names now; none for a teammate this
    /// person blocked, before the server's next list leaves the version out. While a newer version downloads, the picture this phone holds
    /// stays, so the person never flips back to initials.
    func image(of userID: UUID) -> UIImage? {
        guard !store.isBlocked(.account(userID)), let version = version(of: userID) else { return nil }
        return image(of: userID, version: version) ?? held(of: userID)
    }

    /// Whatever picture this phone holds for an account, at any version.
    private func held(of userID: UUID) -> UIImage? {
        if let hit = held[userID] { return hit.image }
        for url in files(of: userID) {
            guard let version = Int(url.deletingPathExtension().lastPathComponent.dropFirst(userID.uuidString.count + 1)),
                let data = try? Data(contentsOf: url), let image = UIImage(data: data)
            else { continue }
            held[userID] = (version, image)
            return image
        }
        return nil
    }

    /// The picture for a name in the open group: only when exactly one member has that name, that member has a picture and this
    /// person has not blocked them.
    func image(named name: String) -> UIImage? {
        let same = (store.account?.members ?? []).filter { $0.displayName == name }
        guard same.count == 1 else { return nil }
        return image(of: same[0].userID)
    }

    private func version(of userID: UUID) -> Int? {
        if store.account?.user.id == userID { return store.account?.user.photoVersion }
        return store.account?.members.first { $0.userID == userID }?.photoVersion
    }

    // MARK: Keeping them

    /// This person's own picture, which this phone just sent: kept at the version the server answered, with no download.
    func keep(own data: Data, version: Int, of userID: UUID) {
        save(data, userID, version, since: generation)
    }

    /// Starts downloading every picture of the open group the phone does not hold at the member list's version, after any pass
    /// already running, and returns at once. Offline, what is kept stays.
    func refresh() {
        let previous = downloads
        let generation = generation
        downloads = Task {
            await previous?.value
            await download(since: generation)
        }
    }

    /// Waits for the downloads started so far.
    func downloaded() async {
        await downloads?.value
    }

    private func download(since generation: Int) async {
        guard let church = store.account?.church else { return }
        let me = store.account?.user.id
        for member in store.account?.members ?? [] where member.userID != me {
            guard generation == self.generation else { return }
            // No version: they removed their picture, or this person blocked them. Their kept picture goes too.
            guard let version = member.photoVersion else {
                forget(member.userID)
                continue
            }
            await fetch(church.id, member.userID, version, since: generation)
        }
        if generation == self.generation { forgetLeftMembers() }
        // A person's own picture that another device set: this phone reads it too.
        if generation == self.generation, let me, let version = store.account?.user.photoVersion, image(of: me, version: version) == nil {
            await fetchOwn(me, version, since: generation)
        }
    }

    private func fetch(_ churchID: UUID, _ userID: UUID, _ version: Int, since generation: Int) async {
        guard image(of: userID, version: version) == nil else { return }
        guard let data = try? await client.bytes(.get, "churches/\(churchID.uuidString)/members/\(userID.uuidString)/photo", fresh: true),
            UIImage(data: data) != nil
        else { return }
        save(data, userID, version, since: generation)
    }

    private func fetchOwn(_ userID: UUID, _ version: Int, since generation: Int) async {
        guard let data = try? await client.bytes(.get, "me/photo", fresh: true), UIImage(data: data) != nil else { return }
        save(data, userID, version, since: generation)
    }

    /// Drops what is kept for a person whose picture was removed.
    func forget(_ userID: UUID) {
        let kept = files(of: userID)
        guard held[userID] != nil || !kept.isEmpty else { return }
        held[userID] = nil
        revision += 1
        for url in kept { try? FileManager.default.removeItem(at: url) }
    }

    /// Drops the pictures of people who are in none of this person's groups any more, so a left member's file does not stay on this
    /// phone. The folder serves every group, so a teammate of a parked group keeps theirs.
    func forgetLeftMembers() {
        let account = store.account
        // A group just listed has no members until they are read.
        if account?.church != nil, account?.members.isEmpty == true { return }
        let current = Set((account?.members ?? []).map(\.userID) + store.parkedMembers.map(\.userID) + [account?.user.id].compactMap(\.self))
        for id in Set(held.keys).union(keptIDs()) where !current.contains(id) { forget(id) }
    }

    private func keptIDs() -> [UUID] {
        guard let directory, let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else { return [] }
        return names.compactMap { UUID(uuidString: String($0.prefix(36))) }
    }

    /// Erases every kept picture: signing out and deleting an account do this.
    func eraseAll() {
        generation += 1
        downloads?.cancel()
        downloads = nil
        held = [:]
        revision += 1
        guard let directory else { return }
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: The phone's folder

    private func file(_ userID: UUID, _ version: Int) -> URL {
        (directory ?? FileManager.default.temporaryDirectory).appendingPathComponent("\(userID.uuidString)-\(version).jpg")
    }

    private func files(of userID: UUID) -> [URL] {
        guard let directory, let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else { return [] }
        return names.filter { $0.hasPrefix(userID.uuidString) }.map { directory.appendingPathComponent($0) }
    }

    /// Keeps a picture, unless the phone was erased or signed out since it was asked for.
    private func save(_ data: Data, _ userID: UUID, _ version: Int, since generation: Int) {
        guard generation == self.generation, store.account != nil, let image = UIImage(data: data) else { return }
        if let directory {
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            for old in files(of: userID) { try? FileManager.default.removeItem(at: old) }
            do {
                try data.write(to: file(userID, version), options: .atomic)
            } catch {
                PLLog.account.error("A profile picture could not be written: \(PLLog.describe(error), privacy: .public)")
            }
        }
        held[userID] = (version, image)
        revision += 1
    }
}
