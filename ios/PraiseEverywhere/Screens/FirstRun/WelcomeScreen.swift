import AuthenticationServices
import SwiftUI

enum FirstRunStep: Hashable { case welcome, choose, join, create, band, invite }

/// First run (PRD 7.3 screens 1 to 4): Welcome with no sign-in, How will you play? (Just me, a church team or a code), then
/// Create a church or Join with a code. Sign in with Apple moves to the step that creates or joins. Just me needs no account.
/// A Just me player who later starts or joins a group comes back here from Practice or Groups and `close` takes them back.
struct WelcomeScreen: View {
    @Environment(AccountModel.self) private var account
    @Environment(ChurchStore.self) private var store
    @Environment(\.authorizationController) private var authorization
    /// Where first run starts when a launch route says so, or Practice sends a Just me player; otherwise it follows the account.
    var start: FirstRunStep?
    /// Set when first run was opened from inside the app: Back on its first step closes it.
    var close: (() -> Void)?
    @State private var chosen: FirstRunStep?

    private var step: FirstRunStep {
        if let chosen { return chosen }
        if let start { return start }
        if account.pendingInviteCode != nil { return .join }
        return account.snapshot != nil ? .choose : .welcome
    }

    var body: some View {
        switch step {
        case .welcome: welcome
        case .choose: ChooseStep(back: close ?? { chosen = .welcome }, go: { chosen = $0 }, justMe: { store.startJustMe(); close?() })
        case .join: JoinStep(back: close ?? { chosen = .welcome }, onJoined: { close?() }, onSignedIn: { chosen = $0 ? nil : .choose; if $0 { close?() } })
        case .create: CreateChurchStep(back: close ?? { chosen = .choose }, onCreated: { chosen = .invite }, onRestored: { close?() })
        case .band: StartBandStep(back: close ?? { chosen = .choose }, onCreated: { chosen = .invite }, onRestored: { close?() })
        case .invite: InviteStep()
        }
    }

    /// Sign in with Apple from Welcome: a person with groups lands in the app (RootView ends first run); one with none goes on to choose.
    private func signIn() {
        Task {
            if await signInIfNeeded(account, authorization) {
                if account.hasChurch { close?() } else { chosen = .choose }
            }
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image("LogoReversed").resizable().scaledToFit().frame(width: 200).padding(.leading, -10)
                .accessibilityLabel("Play Skillfully")
            Text("Your songs, in your key, ready to play.").font(PEFont.display(PEText.displayXL.token.size, relativeTo: .largeTitle)).tracking(-0.9)
                .foregroundStyle(PEColor.palette("sprout-400")).padding(.top, 28).accessibilityAddTraits(.isHeader)
            Text("Charts, a click and a stage view that works without Wi-Fi. For you, your band or your church team.")
                .peText(.callout, color: PEColor.palette("green-200")).padding(.top, 14)
            Spacer(minLength: PESpace.s8)
            VStack(spacing: 10) {
                Button { chosen = .choose } label: {
                    Text("Get started").font(PEFont.sans(600, 17, relativeTo: .body))
                        .foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 56).background(.white, in: Capsule()).contentShape(Capsule())
                }
                .buttonStyle(PEPressStyle(dims: false))
                Button { chosen = .join } label: {
                    Text("I have an invite code").font(PEFont.sans(600, 16, relativeTo: .callout)).foregroundStyle(PEColor.palette("sprout-300"))
                        .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(PEPressStyle())
                // A returning person (a new phone, a reinstall) signs in here and their groups come back; nothing is created.
                Button { signIn() } label: {
                    Text("I already have an account").font(PEFont.sans(600, 16, relativeTo: .callout)).foregroundStyle(PEColor.palette("sprout-300"))
                        .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(PEPressStyle())
                .disabled(account.busy)
                .accessibilityIdentifier("welcome-sign-in")
                if let failure = account.failure {
                    Text(failure).peText(.subhead, color: PEColor.danger).accessibilityIdentifier("first-run-failure")
                }
            }
            Text("\u{201C}Play skillfully, and shout for joy.\u{201D} Psalm 33:3")
                .font(PEFont.display(14, italic: true, relativeTo: .footnote)).foregroundStyle(PEColor.palette("linen-300"))
                .frame(maxWidth: .infinity).multilineTextAlignment(.center).padding(.top, 10)
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, 28).padding(.top, 72).padding(.bottom, PESpace.s8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PEColor.palette("green-950"))
        .environment(\.colorScheme, .dark)
    }
}

/// Apple's sheet, then the server, for the step that creates or joins. Already signed in, it does nothing and says so.
/// A test run (`-peTestSignIn`) uses the test server's sign-in instead of Apple's sheet.
@MainActor
func signInIfNeeded(_ account: AccountModel, _ authorization: AuthorizationController) async -> Bool {
    if account.isSignedIn { return true }
    if let test = LaunchState.testSignIn {
        await account.signInForTest(id: test.id, name: test.name)
    } else {
        do {
            guard let credential = try await AppleSignIn.request(using: authorization) else { return false }
            await account.signIn(identityToken: credential.identityToken, displayName: credential.displayName, nonce: credential.nonce, authorizationCode: credential.authorizationCode)
        } catch {
            account.failure = error.localizedDescription
            return false
        }
    }
    return account.failure == nil && account.snapshot != nil
}

/// The shared look of a first-run page after Welcome: a back button, a title and a column that scrolls under a bottom button.
private struct StepPage<Content: View, Bottom: View>: View {
    var back: (() -> Void)?
    @ViewBuilder var content: () -> Content
    @ViewBuilder var bottom: () -> Bottom

    var body: some View {
        // The bottom button stays above the keyboard; the rest of the page scrolls under it.
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let back {
                    Button(action: back) {
                        HStack(spacing: 2) { PEIcon(name: "chevron-left", size: 22, color: PEColor.accent); Text("Back").peText(.body, color: PEColor.accent) }
                            .frame(minHeight: PELayout.hitMin).contentShape(Rectangle())
                    }
                    .buttonStyle(PEPressStyle())
                }
                content()
            }
            .frame(maxWidth: 560).padding(.horizontal, 24).padding(.top, 60)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10, content: bottom)
                .frame(maxWidth: 560).padding(.horizontal, 24).padding(.top, PESpace.s6).padding(.bottom, PESpace.s8)
                .frame(maxWidth: .infinity)
                .background(PEColor.bgApp)
        }
        .background(PEColor.bgApp)
    }
}

/// The 16 or older line (PRD Q6). Starts unchecked: the server records it when the person creates or joins.
private struct AgeCheck: View {
    @Binding var ofAge: Bool

    var body: some View {
        Button { ofAge.toggle() } label: {
            HStack(spacing: 10) {
                Image(systemName: ofAge ? "checkmark.square.fill" : "square").font(.system(size: 20)).foregroundStyle(ofAge ? PEColor.accent : PEColor.textTertiary)
                Text("I am 16 or older").peText(.subhead)
            }
            .frame(minHeight: PELayout.hitMin).contentShape(Rectangle())
        }
        .buttonStyle(PEPressStyle(dims: false))
        .accessibilityAddTraits(ofAge ? .isSelected : [])
    }
}

private struct FailureLine: View {
    let text: String?
    var body: some View {
        if let text { Text(text).peText(.subhead, color: PEColor.danger).accessibilityIdentifier("first-run-failure") }
    }
}

/// How will you play? (PRD 7.3 screen 2). Just me starts at once, with no account. Starting a band joins this list with bands (piece 7).
private struct ChooseStep: View {
    let back: () -> Void
    let go: (FirstRunStep) -> Void
    let justMe: () -> Void

    var body: some View {
        StepPage(back: back) {
            Text("How will you play?").peText(.displayL).accessibilityAddTraits(.isHeader)
            Text("You can add a church team later.").peText(.callout, color: PEColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 12) {
                ChoiceRow(icon: "user", title: "Just me", detail: "Your own songs, practice and stage mode. No account needed.", id: "choice-just-me", action: justMe)
                ChoiceRow(icon: "users", title: "With my band", detail: "Shared songs, setlists and a feed for notes.", id: "choice-band") { go(.band) }
                ChoiceRow(icon: "church", title: "With my church team", detail: "Sunday setlists, the rota and the team feed.", id: "choice-church") { go(.create) }
            }
        } bottom: {
            PEButton(title: "Join with a code or link", variant: .secondary, size: .lg, full: true) { go(.join) }
        }
    }
}

private struct ChoiceRow: View {
    let icon: String
    let title: String
    let detail: String
    let id: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 14) {
                PEIcon(name: icon, size: 22, color: PEColor.accentSoftText).frame(width: 44, height: 44)
                    .background(PEColor.accentSoft, in: RoundedRectangle(cornerRadius: PERadius.md, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).peText(.headline)
                    Text(detail).peText(.subhead, color: PEColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(PEColor.surfaceCard, in: RoundedRectangle(cornerRadius: PERadius.card, style: .continuous)).peShadow(.xs)
            .contentShape(RoundedRectangle(cornerRadius: PERadius.card, style: .continuous))
        }
        .buttonStyle(PEPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }
}

private struct JoinStep: View {
    @Environment(AccountModel.self) private var account
    @Environment(\.authorizationController) private var authorization
    let back: () -> Void
    let onJoined: () -> Void
    /// After Sign in with Apple alone; true when the person already belongs to a church, so the app takes over.
    let onSignedIn: (Bool) -> Void
    @State private var code = ""
    @State private var ofAge = false
    @State private var preview: InvitePreviewDTO?
    @State private var checked = false
    @State private var codeFocused = false

    var body: some View {
        StepPage(back: back) {
            Text("Join with a code").peText(.displayL).accessibilityAddTraits(.isHeader)
            Text("Enter the 6-character code your leader sent, or tap their invite link.").peText(.callout, color: PEColor.textSecondary)
                // Keeps both lines when the keyboard takes the page's height.
                .fixedSize(horizontal: false, vertical: true)
            // The keyboard's return key joins too, so nobody has to find the button under the keyboard.
            InviteCodeField(code: $code, focused: $codeFocused) { if canJoin { join() } }
            if let preview {
                VStack(alignment: .leading, spacing: 10) {
                    Text(preview.kind == .band ? "\(preview.churchName) · Band" : "\(preview.churchName) · \(preview.teamName)").peText(.headline)
                    AgeCheck(ofAge: $ofAge)
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(PEColor.surfaceCard, in: RoundedRectangle(cornerRadius: PERadius.card, style: .continuous)).peShadow(.xs)
            } else if !account.isSignedIn {
                AgeCheck(ofAge: $ofAge)
            } else if checked, InviteCode.isComplete(code) {
                Text("That code is not live. Check it, or ask your leader for a new one.").peText(.subhead, color: PEColor.danger)
                    .accessibilityIdentifier("code-not-live")
            }
            FailureLine(text: account.failure)
        } bottom: {
            PEButton(title: account.isSignedIn ? "Join" : "Sign in with Apple and join", size: .lg, full: true, action: join).disabled(!canJoin)
            // A returning person on a new phone has no code to enter: signing in brings their church back.
            if !account.isSignedIn {
                PEButton(title: "Sign in with Apple", variant: .plain, full: true) {
                    Task { if await signInIfNeeded(account, authorization) { onSignedIn(account.hasChurch) } }
                }
                .disabled(account.busy)
            }
        }
        .onAppear {
            account.failure = nil
            if let pending = account.pendingInviteCode { code = pending } else { codeFocused = true }
        }
        .task(id: code) {
            preview = nil; checked = false
            guard InviteCode.isComplete(code), account.isSignedIn else { return }
            preview = await account.preview(code: code)
            checked = true
        }
    }

    /// The server shows what a code opens only to a signed-in person, so before sign-in the code's shape is all that is checked.
    private var canJoin: Bool { (account.isSignedIn ? preview != nil : InviteCode.isComplete(code)) && ofAge && !account.busy }

    private func join() {
        Task {
            guard await signInIfNeeded(account, authorization) else { return }
            if await account.join(code: code) { onJoined() }
        }
    }
}

private struct CreateChurchStep: View {
    @Environment(AccountModel.self) private var account
    @Environment(\.authorizationController) private var authorization
    let back: () -> Void
    let onCreated: () -> Void
    /// Signing in found groups this person already has: they open, nothing is created.
    let onRestored: () -> Void
    @State private var name = ""
    @State private var country = Locale.current.localizedString(forRegionCode: Locale.current.region?.identifier ?? "") ?? ""
    @State private var ccli = ""
    @State private var team = "Sunday band"
    @State private var ofAge = false

    var body: some View {
        StepPage(back: back) {
            Text("Create a church").peText(.displayL).accessibilityAddTraits(.isHeader)
            PETextField(label: "Church name", placeholder: "Riverside Church", text: $name).accessibilityIdentifier("church-name")
            PETextField(label: "Country", placeholder: "Netherlands", text: $country).accessibilityIdentifier("church-country")
            PETextField(label: "CCLI licence number (optional)", placeholder: "1234567", text: $ccli).keyboardType(.numberPad).accessibilityIdentifier("church-ccli")
            PETextField(label: "First team", placeholder: "Sunday band", text: $team, helper: "The group you will invite first.").accessibilityIdentifier("church-team")
            AgeCheck(ofAge: $ofAge)
            FailureLine(text: account.failure)
        } bottom: {
            PEButton(title: account.isSignedIn ? "Create church" : "Sign in with Apple and create", size: .lg, full: true) {
                Task {
                    let wasSignedIn = account.isSignedIn
                    guard await signInIfNeeded(account, authorization) else { return }
                    if await account.createChurch(name: name, country: country, ccli: ccli, team: team, freshSignIn: !wasSignedIn) { onCreated() }
                    else if !wasSignedIn, account.hasChurch, account.failure == nil { onRestored() }
                }
            }
            .disabled(!ready || account.busy)
        }
        .onAppear { account.failure = nil }
    }

    private var ready: Bool {
        ofAge && ![name, country, team].contains { $0.trimmingCharacters(in: .whitespaces).isEmpty }
    }
}

/// Start your band (PRD K, screen 24): a name, the part its starter plays and the age line. No country and no CCLI licence.
private struct StartBandStep: View {
    @Environment(AccountModel.self) private var account
    @Environment(\.authorizationController) private var authorization
    let back: () -> Void
    let onCreated: () -> Void
    let onRestored: () -> Void
    @State private var name = ""
    @State private var part = ""
    @State private var ofAge = false

    var body: some View {
        StepPage(back: back) {
            Text("Start your band").peText(.displayL).accessibilityAddTraits(.isHeader)
            PETextField(label: "Band name", placeholder: "The Wanderers", text: $name).accessibilityIdentifier("band-name")
            PETextField(label: "Your part", placeholder: "Drums", text: $part, helper: "Your bandmates join free.").accessibilityIdentifier("band-part")
            AgeCheck(ofAge: $ofAge)
            FailureLine(text: account.failure)
        } bottom: {
            PEButton(title: account.isSignedIn ? "Start band" : "Sign in with Apple and start", size: .lg, full: true) {
                Task {
                    let wasSignedIn = account.isSignedIn
                    guard await signInIfNeeded(account, authorization) else { return }
                    if await account.createBand(name: name, part: part, freshSignIn: !wasSignedIn) { onCreated() }
                    else if !wasSignedIn, account.hasChurch, account.failure == nil { onRestored() }
                }
            }
            .disabled(!ready || account.busy)
        }
        .onAppear { account.failure = nil }
    }

    private var ready: Bool { ofAge && !name.trimmingCharacters(in: .whitespaces).isEmpty }
}

/// After creating a church: the team's invite code and link (PRD 7.3 screen 3, "Next: invite").
private struct InviteStep: View {
    @Environment(AccountModel.self) private var account

    var body: some View {
        StepPage(back: nil) {
            let band = account.snapshot?.church?.kind == .band
            Text(band ? "Invite your band" : "Invite your team").peText(.displayL).accessibilityAddTraits(.isHeader)
            Text("\(account.snapshot?.church?.name ?? (band ? "Your band" : "Your church")) is ready. Share this code or link with your \(band ? "band" : "team").")
                .peText(.callout, color: PEColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            if let code = account.snapshot?.inviteCode {
                InviteCard(code: code, link: account.inviteLink)
            }
        } bottom: {
            PEButton(title: "Done", size: .lg, full: true) { account.finishInviting() }
        }
    }
}

/// The invite code in the design's hyphenated shape, with a Share button for the link.
struct InviteCard: View {
    let code: String
    let link: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(InviteCode.format(code)).font(PEFont.font(family: .mono, weight: 500, size: 28, relativeTo: .title)).foregroundStyle(PEColor.textPrimary).accessibilityLabel("Invite code \(code.map(String.init).joined(separator: " "))")
                .accessibilityIdentifier("invite-code-value")
            Text("Valid for a week.").peText(.subhead, color: PEColor.textSecondary)
            if let link { ShareLink(item: link) { Text("Share invite link").peText(.body, color: PEColor.accent).frame(minHeight: PELayout.hitMin, alignment: .leading) } }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(PEColor.surfaceCard, in: RoundedRectangle(cornerRadius: PERadius.card, style: .continuous)).peShadow(.xs)
    }
}
