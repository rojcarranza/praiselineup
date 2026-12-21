import Foundation
import StoreKit

/// What the App Store said about Plus: Apple's signed transaction, which the server checks, and whether Apple took it back.
struct PlusReceipt: Equatable, Sendable {
    var jws: String
    var revoked: Bool
}

enum PlusPurchaseResult: Equatable, Sendable {
    case bought(PlusReceipt)
    case cancelled
    /// Ask to Buy or a slow bank: Apple finishes it later and it arrives through `updates`.
    case pending
}

/// The App Store as the Plus screens use it. StoreKit in the app; a fake in screenshots and UI tests (`-plStore`).
protocol PlusStorefront: Sendable {
    /// The price as the store shows it ("$14.99"); nil when the product cannot be found.
    func price() async throws -> String?
    func purchase() async throws -> PlusPurchaseResult
    /// The Plus the App Store holds for this Apple ID right now, if any.
    func current() async -> PlusReceipt?
    /// The newest Plus transaction, refunded or not: how a refund that arrived while the app was closed is found on the next launch.
    func latest() async -> PlusReceipt?
    /// Asks the App Store to bring back earlier purchases, then reads them (App Store guideline 3.1.1).
    func restore() async throws -> PlusReceipt?
    /// Purchases and refunds that finish outside a purchase the person just made.
    func updates() -> AsyncStream<PlusReceipt>
}

/// The App Store answered, but not with a purchase.
struct StoreProblem: LocalizedError {
    var message: String
    var errorDescription: String? { message }
}

enum PlusProduct {
    /// Must match the product created in App Store Connect and the server's `<bundle id>.plus`.
    static let id = "com.rojcarranza.praiselineup.plus"
}

struct StoreKitStorefront: PlusStorefront {
    func price() async throws -> String? {
        try await Product.products(for: [PlusProduct.id]).first?.displayPrice
    }

    func purchase() async throws -> PlusPurchaseResult {
        guard let product = try await Product.products(for: [PlusProduct.id]).first else {
            throw StoreProblem(message: String(localized: "Plus is not available in the App Store right now. Try again later."))
        }
        switch try await product.purchase() {
        case .success(let verification):
            guard let receipt = await Self.accept(verification) else {
                throw StoreProblem(
                    message: String(localized: "The App Store could not confirm this purchase. You were not charged twice; try Restore purchase."))
            }
            return .bought(receipt)
        case .userCancelled: return .cancelled
        case .pending: return .pending
        @unknown default: return .pending
        }
    }

    func current() async -> PlusReceipt? {
        for await verification in Transaction.currentEntitlements {
            if case .verified(let t) = verification, t.productID == PlusProduct.id, t.revocationDate == nil {
                return PlusReceipt(jws: verification.jwsRepresentation, revoked: false)
            }
        }
        return nil
    }

    func latest() async -> PlusReceipt? {
        guard let verification = await Transaction.latest(for: PlusProduct.id), case .verified(let t) = verification else { return nil }
        return PlusReceipt(jws: verification.jwsRepresentation, revoked: t.revocationDate != nil)
    }

    func restore() async throws -> PlusReceipt? {
        try await AppStore.sync()
        return await current()
    }

    func updates() -> AsyncStream<PlusReceipt> {
        AsyncStream { continuation in
            let task = Task {
                for await verification in Transaction.updates {
                    if let receipt = await Self.accept(verification) { continuation.yield(receipt) }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Finishes a verified Plus transaction and returns what the server needs; nil for another product or one StoreKit could not verify.
    /// `PlusTests` hand it the purchases they make in StoreKit's test store.
    static func accept(_ verification: VerificationResult<Transaction>) async -> PlusReceipt? {
        guard case .verified(let t) = verification, t.productID == PlusProduct.id else { return nil }
        await t.finish()
        return PlusReceipt(jws: verification.jwsRepresentation, revoked: t.revocationDate != nil)
    }
}

#if DEBUG
    /// `-plStore ok|empty|offline`: a store that needs no Apple ID, for pictures and UI tests. `ok` sells Plus, `empty` has nothing to restore,
    /// `offline` cannot reach the App Store.
    struct FakeStorefront: PlusStorefront {
        var mode: String

        func price() async throws -> String? {
            if mode == "offline" { throw URLError(.notConnectedToInternet) }
            return "$14.99"
        }
        func purchase() async throws -> PlusPurchaseResult {
            if mode == "offline" { throw URLError(.notConnectedToInternet) }
            return .bought(PlusReceipt(jws: "fake", revoked: false))
        }
        func current() async -> PlusReceipt? { nil }
        func latest() async -> PlusReceipt? { nil }
        func restore() async throws -> PlusReceipt? {
            if mode == "offline" { throw URLError(.notConnectedToInternet) }
            return mode == "ok" ? PlusReceipt(jws: "fake", revoked: false) : nil
        }
        func updates() -> AsyncStream<PlusReceipt> { AsyncStream { $0.finish() } }
    }
#endif
