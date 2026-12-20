import SwiftUI

/// The Plus offer (PRD screen 34, design PlusSheet): what Plus adds, its one price, Buy Plus and Restore purchase.
/// Buying asks the person to sign in first (Apple or Google) so the songs have an account to sync to; churches never see this unless they open it.
struct PlusSheet: View {
    var onClose: () -> Void
    @Environment(PlusModel.self) private var plus
    @Environment(AccountModel.self) private var account
    @Environment(ChurchStore.self) private var store
    @Environment(\.authorizationController) private var authorization
    @State private var signInRequest = SignInRequest()

    private var message: (tone: PLBannerTone, title: String, text: String?)? {
        switch plus.status {
        case .buying, .restoring, .idle: nil
        case .bought:
            (.info, "Plus bought", plus.needsSignIn ? "Sign in from Settings to sync your songs." : "Thank you. Your songs sync between your iPhone and iPad.")
        case .pending: (.info, "Waiting for approval", "Apple will finish the purchase once it is approved. Plus turns on by itself.")
        case .nothingToRestore: (.info, "Nothing to restore", "This Apple ID has not bought Plus.")
        case .offline: (.offline, "No network", "Connect to the internet and try again. Your songs are safe on this device.")
        case .failed(let words): (.danger, "That did not work", words)
        }
    }

    var body: some View {
        PLSheetContent(title: "PraiseLineup Plus", onClose: onClose) {
            VStack(alignment: .leading, spacing: PLSpace.s6) {
                VStack(alignment: .leading, spacing: PLSpace.s3) {
                    ForEach(["Unlimited songs of your own", "Sync and backup on iPhone and iPad", "Group songs never count toward the 30"], id: \.self) {
                        line in
                        HStack(alignment: .firstTextBaseline, spacing: PLSpace.s4) {
                            PLIcon(name: "check", size: 14, color: PLColor.accent)
                            plLocalized(line).plText(.body)
                        }
                    }
                }
                HStack(spacing: PLSpace.s5) {
                    Text("\(plus.price) once").plText(.headline)
                    Text("Yours to keep, no renewals").plText(.subhead, color: PLColor.textSecondary)
                }
                .padding(PLSpace.s5).frame(maxWidth: .infinity, alignment: .leading)
                .background(PLColor.surfaceTint, in: RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous))
                if let message {
                    PLBanner(tone: message.tone, title: message.title, message: message.text).accessibilityIdentifier("plus-status")
                }
                if store.hasPlus {
                    PLButton(title: "Done", size: .lg, full: true, action: onClose).accessibilityIdentifier("plus-done")
                } else {
                    PLButton(title: plus.status == .buying ? "Buying…" : "Buy Plus", size: .lg, full: true) {
                        Task { await plus.buy(signIn: signIn) }
                    }
                    .disabled(plus.busy).accessibilityIdentifier("buy-plus")
                }
                PLButton(title: plus.status == .restoring ? "Restoring…" : "Restore purchase", variant: .plain, full: true) {
                    Task { await plus.restore(signIn: signIn) }
                }
                .disabled(plus.busy).accessibilityIdentifier("restore-plus")
                Text("Churches stay free. Anyone joins any group free.").plText(.subhead, color: PLColor.textSecondary)
            }
        }
        .accessibilityIdentifier("plus-sheet")
        .signInSheet(signInRequest)
    }

    private func signIn() async -> Bool { await signInRequest.signIn(account, authorization) }
}
