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

    private let store: ChurchStore
    private let account: AccountModel
    private let storefront: PlusStorefront
    /// Fake stores skip the server: a picture or a UI test of the sheet has no Apple-signed transaction to send.
    private let reportsToServer: Bool
    private(set) var status: Status = .idle
    private(set) var price = "$14.99"
    /// Plus is on here but the server has not been told, or the songs are not synced yet.
    private(set) var needsSignIn = false
    private var listener: Task<Void, Never>?

    init(store: ChurchStore, account: AccountModel, storefront: PlusStorefront = StoreKitStorefront(), reportsToServer: Bool = true) {
        self.store = store
        self.account = account
        self.storefront = storefront
        self.reportsToServer = reportsToServer
    }

    var busy: Bool { status == .buying || status == .restoring }

    /// Launch and return to the app: the price, Plus the App Store holds, and purchases or refunds that finished while away.
    func start() async {
        if let shown = try? await storefront.price() { price = shown }
        if let receipt = await storefront.current() { await apply(receipt) }
        else if store.hasPlus, let latest = await storefront.latest(), latest.revoked { await apply(latest) }
        if listener == nil {
            listener = Task { [weak self, storefront] in
                for await receipt in storefront.updates() { await self?.apply(receipt) }
            }
        }
        if store.hasPlus { await syncSongs() }
    }

    /// Stops listening for purchases and refunds. StoreKit hands each update to one listener, so a model that is done must let go.
    func stop() { listener?.cancel(); listener = nil }

    /// Buy Plus. A Just me player signs in with Apple first, so the songs have an account to sync to.
    func buy(signIn: () async -> Bool) async {
        guard !busy else { return }
        status = .buying
        do {
            if reportsToServer, !account.isSignedIn, !(await signIn()) { status = .idle; return }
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
            guard let receipt = try await storefront.restore() else { status = .nothingToRestore; return }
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
            status = .failed("This purchase is already used by another account. Sign in with that account, or contact support.")
        } catch {
            // Offline or the server is down: Plus stays on and the next launch sends the receipt again.
        }
    }

    // MARK: Own songs

    /// Sends the own songs changed here and takes the newer ones from the server. Needs Plus and an account.
    func syncSongs() async {
        guard reportsToServer, store.hasPlus, account.isSignedIn else { return }
        let sent = store.ownSongsForSync()
        do {
            let remote: [OwnSongDTO] = try await account.api.value(.put, "plus/songs", body: sent)
            store.mergeOwnSongs(remote)
        } catch {
            // 402 means the server has not seen the receipt yet; offline means later. Either way the next round tries again.
        }
    }

    private static func failure(_ error: Error) -> Status {
        if let problem = error as? StoreProblem { return .failed(problem.message) }
        if let api = error as? APIError { return api.isOffline ? .offline : .failed(api.message) }
        if error is URLError { return .offline }
        return .failed("The App Store could not finish this. Try again.")
    }
}

struct PurchaseBody: Encodable { var signedTransaction: String }

/// A song as the server stores it: the app's own JSON in `body`, so the server never needs to know the chart format.
struct OwnSongDTO: Codable, Equatable {
    var id: String
    var body: String
    var updatedAt: Date
    var deleted: Bool
}
