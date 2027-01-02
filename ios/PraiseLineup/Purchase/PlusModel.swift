import Foundation
import Observation

/// Buying Plus, restoring it and keeping a Plus person's own songs in step across their devices (PRD N).
/// The App Store is the authority that Plus was bought; the server checks Apple's signature before it syncs any song.
@Observable
@MainActor
final class PlusModel {
    enum Status: Equatable {
        case idle, buying, restoring
        case bought
        case pending
        case nothingToRestore
        case offline
        case failed(String)
    }

    private let store: Store
    private let account: AccountModel
    private let storefront: PlusStorefront
    /// Fake stores skip the server: a picture or a UI test of the sheet has no Apple-signed transaction to send.
    private let reportsToServer: Bool
    private(set) var status: Status = .idle
    private(set) var price = "$14.99"
    /// Plus is on here but the server has not been told, or the songs are not synced yet.
    private(set) var needsSignIn = false
    /// Why the server refused the last round of own songs, in words for Settings; nil once a round goes through.
    private(set) var syncProblem: String?
    private var listener: Task<Void, Never>?

    /// What one `PUT plus/songs` may carry. The server takes up to 1 MB and 500 songs in a request (the backend's TECH-SPEC 3e);
    /// a round sends at most half that size, so a long song still fits beside others.
    static let requestBytes = 512 * 1024
    static let requestSongs = 500

    init(store: Store, account: AccountModel, storefront: PlusStorefront = StoreKitStorefront(), reportsToServer: Bool = true) {
        self.store = store
        self.account = account
        self.storefront = storefront
        self.reportsToServer = reportsToServer
    }

    var busy: Bool { status == .buying || status == .restoring }

    /// Launch and return to the app: the price, Plus the App Store holds, and purchases or refunds that finished while away.
    func start() async {
        // Free for now: no App Store check; every signed-in account syncs its own songs.
        guard Payments.enabled else {
            await syncSongs()
            return
        }
        if let shown = try? await storefront.price() { price = shown }
        if let receipt = await storefront.current() {
            await apply(receipt)
        } else if store.hasPlus, let latest = await storefront.latest(), latest.revoked {
            await apply(latest)
        }
        if listener == nil {
            listener = Task { [weak self, storefront] in
                for await receipt in storefront.updates() { await self?.apply(receipt) }
            }
        }
        if store.hasPlus { await syncSongs() }
    }

    /// Stops listening for purchases and refunds. StoreKit hands each update to one listener, so a model that is done must let go.
    func stop() {
        listener?.cancel()
        listener = nil
    }

    /// Buy Plus. A Just me player signs in with Apple first, so the songs have an account to sync to.
    func buy(signIn: () async -> Bool) async {
        guard !busy else { return }
        status = .buying
        do {
            if reportsToServer, !account.isSignedIn, !(await signIn()) {
                status = .idle
                return
            }
            switch try await storefront.purchase() {
            case .bought(let receipt): await apply(receipt)
            case .cancelled: status = .idle
            case .pending: status = .pending
            }
        } catch {
            status = Self.failure(error)
        }
    }

    /// Restore purchase: on a new or reset device, brings Plus back and then the songs.
    func restore(signIn: () async -> Bool) async {
        guard !busy else { return }
        status = .restoring
        do {
            guard let receipt = try await storefront.restore() else {
                status = .nothingToRestore
                return
            }
            if reportsToServer, !account.isSignedIn { _ = await signIn() }
            await apply(receipt)
        } catch {
            status = Self.failure(error)
        }
    }

    /// Plus on or off as the receipt says, told to the server, then the songs.
    private func apply(_ receipt: PlusReceipt) async {
        if receipt.revoked { store.revokePlus() } else { store.grantPlus() }
        status = receipt.revoked ? .idle : .bought
        guard reportsToServer else { return }
        needsSignIn = !receipt.revoked && !account.isSignedIn
        guard account.isSignedIn else { return }
        do {
            try await account.api.run(.post, "plus/purchase", body: PurchaseBody(signedTransaction: receipt.jws))
            if !receipt.revoked { await syncSongs() }
        } catch let error as APIError where error.isConflict {
            store.revokePlus()
            status = .failed(String(localized: "This purchase is already used by another account. Sign in with that account, or contact support."))
        } catch {
            // Offline or the server is down: Plus stays on and the next launch sends the receipt again.
        }
    }

    // MARK: Own songs

    /// Sends the own songs here and takes the newer ones from the server. Needs an account, and Plus while payment is on (`Payments`). A library bigger than one
    /// request goes in several; each answer holds every song the server has, so the last one that came back is merged.
    /// A refusal is kept for Settings and the other requests still go; no network says nothing, and the next round tries again.
    func syncSongs() async {
        guard reportsToServer, store.hasPlus || !Payments.enabled, account.isSignedIn else { return }
        var remote: [OwnSongDTO]?
        var sent: [OwnSongDTO] = []
        var refusal: String?
        var offline = false
        for part in OwnSongDTO.requests(store.ownSongsForSync(), maxBytes: Self.requestBytes, maxSongs: Self.requestSongs) {
            do {
                remote = try await account.api.value(.put, "plus/songs", body: part)
                sent += part
            } catch let error as APIError where error.isOffline {
                offline = true
                break
            } catch is SignInChanged {
                // What the earlier requests brought is the last person's too: nothing is merged.
                return
            } catch {
                refusal = refusal ?? Self.refusal(error)
            }
        }
        if let remote { store.mergeOwnSongs(remote, answering: sent) }
        if refusal != nil || !offline { syncProblem = refusal }
    }

    /// The server's refusal in words a person can act on. 402: the server has no purchase for this account yet. 413: a song is
    /// larger than the server takes (or the server still has its old 16 KB limit).
    private static func refusal(_ error: Error) -> String {
        guard let api = error as? APIError else { return String(localized: "Something went wrong on the server. Try again.") }
        switch api.status {
        case 402: return String(localized: "The server has not confirmed your Plus purchase yet. Tap Restore purchase to send it again.")
        case 413: return String(localized: "A song is too large for the server. Shorten your longest song and the next sync tries again.")
        default: return api.message
        }
    }

    private static func failure(_ error: Error) -> Status {
        if let problem = error as? StoreProblem { return .failed(problem.message) }
        if let api = error as? APIError { return api.isOffline ? .offline : .failed(api.message) }
        if error is URLError { return .offline }
        return .failed(String(localized: "The App Store could not finish this. Try again."))
    }
}

struct PurchaseBody: Encodable { var signedTransaction: String }

/// A song as the server stores it: the app's own JSON in `body`, so the server never needs to know the chart format.
struct OwnSongDTO: Codable, Equatable {
    var id: String
    var body: String
    var updatedAt: Date
    var deleted: Bool
    /// The body this one is counted from, while a change of the song waits; the server then writes only the fields that differ.
    var from: String?

    /// The songs split into requests of at most `maxBytes` of JSON and `maxSongs` songs, in order. A song bigger than `maxBytes`
    /// goes alone, for the server to take or refuse. No songs is one empty request, which still brings the server's songs.
    static func requests(_ songs: [OwnSongDTO], maxBytes: Int, maxSongs: Int) -> [[OwnSongDTO]] {
        var parts: [[OwnSongDTO]] = [[]]
        var bytes = 2  // the list's brackets
        for song in songs {
            let size = ((try? APIClient.encode(song))?.count ?? song.body.utf8.count) + 1  // and its comma
            if !parts[parts.count - 1].isEmpty, bytes + size > maxBytes || parts[parts.count - 1].count == maxSongs {
                parts.append([])
                bytes = 2
            }
            parts[parts.count - 1].append(song)
            bytes += size
        }
        return parts
    }
}
