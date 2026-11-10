import AuthenticationServices
import SwiftUI

enum FirstRunStep: Hashable { case welcome, choose, join, create, band, invite }

/// First run (PRD 7.3 screens 1 to 4): Welcome with no sign-in, How will you play? (Just me, a church team or a code), then
/// Create a church or Join with a code. Signing in (Apple or Google, `SignInSheet`) moves to the step that creates or joins. Just me needs no account.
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
    /// One sign-in sheet for every step, shown over first run in the app's own light or dark.
    @State private var signInRequest = SignInRequest()

    private var step: FirstRunStep {
        if let chosen { return chosen }
        if let start { return start }
        if account.pendingInviteCode != nil { return .join }
        return account.snapshot != nil ? .choose : .welcome
    }

    var body: some View {
        steps
            .signInSheet(signInRequest)
            .environment(signInRequest)
    }

    @ViewBuilder private var steps: some View {
        switch step {
        case .welcome: welcome
        case .choose: ChooseStep(back: close ?? { chosen = .welcome }, go: { chosen = $0 }, justMe: { store.startJustMe(); close?() })
        case .join: JoinStep(back: close ?? { chosen = .welcome }, onJoined: { close?() }, onSignedIn: { chosen = $0 ? nil : .choose; if $0 { close?() } })
        case .create: CreateChurchStep(back: close ?? { chosen = .choose }, onCreated: { chosen = .invite }, onRestored: { close?() })
        case .band: StartBandStep(back: close ?? { chosen = .choose }, onCreated: { chosen = .invite }, onRestored: { close?() })
        case .invite: InviteStep()
        }
    }

    /// Signing in from Welcome: a person with groups lands in the app (RootView ends first run); one with none goes on to choose.
    private func signIn() {
        Task {
            if await signInRequest.signIn(account, authorization) {
                if account.hasChurch { close?() } else { chosen = .choose }
            }
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image("LogoReversed").resizable().scaledToFit().frame(width: 200).padding(.leading, -10)
                .accessibilityLabel("PraiseLineup")
            // The design's line under the mark (type-tagline, #C9D6CB); the full verse lives in a church group's Team feed.
            Text("Play skillfully.").font(JBFont.display(20, italic: true, relativeTo: .title3))
                .foregroundStyle(Color(red: 0xC9 / 255, green: 0xD6 / 255, blue: 0xCB / 255)).padding(.top, 10)
                .accessibilityIdentifier("welcome-tagline")
            Text("Your songs, in your key, ready to play.").font(JBFont.display(JBText.displayXL.token.size, relativeTo: .largeTitle)).tracking(-0.9)
                .foregroundStyle(JBColor.palette("sprout-400")).padding(.top, 34).accessibilityAddTraits(.isHeader)
            Text("Charts, a click and a stage view that works without Wi-Fi. For you, your band or your church team.")
                .peText(.callout, color: JBColor.palette("green-200")).padding(.top, 14)
            Spacer(minLength: JBSpace.s8)
            VStack(spacing: 10) {
                Button { chosen = .choose } label: {
                    Text("Get started").font(JBFont.sans(700, 17, relativeTo: .body))
                        .foregroundStyle(JBColor.palette(WelcomeGetStartedStyle.text)).frame(maxWidth: .infinity, minHeight: 56)
                        .background(JBColor.palette(WelcomeGetStartedStyle.fill), in: Capsule()).contentShape(Capsule())
                }
                .buttonStyle(JBPressStyle(dims: false))
                Button { chosen = .join } label: {
                    Text("I have an invite code").font(JBFont.sans(600, 16, relativeTo: .callout)).foregroundStyle(JBColor.palette("sprout-300"))
                        .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(JBPressStyle())
                // A returning person (a new phone, a reinstall) signs in here and their groups come back; nothing is created.
                Button { signIn() } label: {
                    Text("I already have an account").font(JBFont.sans(600, 16, relativeTo: .callout)).foregroundStyle(JBColor.palette("sprout-300"))
                        .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(JBPressStyle())
                .disabled(account.busy)
                .accessibilityIdentifier("welcome-sign-in")
                if let failure = account.failure {
                    Text(failure).peText(.subhead, color: JBColor.danger).accessibilityIdentifier("first-run-failure")
                }
            }
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, 28).padding(.top, 72).padding(.bottom, JBSpace.s8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(JBColor.palette("green-950"))
        .environment(\.colorScheme, .dark)
    }
}

/// Welcome's Get started button, as the PraiseLineup design draws it (ui_kits/ios/WelcomeScreen.jsx): lime fill, dark green words.
enum WelcomeGetStartedStyle {
    static let fill = "sprout-400"
    static let text = "green-950"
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
                        HStack(spacing: 2) { JBIcon(name: "chevron-left", size: 22, color: JBColor.accent); Text("Back").peText(.body, color: JBColor.accent) }
                            .frame(minHeight: JBLayout.hitMin).contentShape(Rectangle())
                    }
                    .buttonStyle(JBPressStyle())
                }
                content()
            }
            .frame(maxWidth: 560).padding(.horizontal, 24).padding(.top, 60)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10, content: bottom)
                .frame(maxWidth: 560).padding(.horizontal, 24).padding(.top, JBSpace.s6).padding(.bottom, JBSpace.s8)
                .frame(maxWidth: .infinity)
                .background(JBColor.bgApp)
        }
        .background(JBColor.bgApp)
    }
}

/// The 16 or older line (PRD Q6). Starts unchecked: the server records it when the person creates or joins.
private struct AgeCheck: View {
    @Binding var ofAge: Bool

    var body: some View {
        Button { ofAge.toggle() } label: {
            HStack(spacing: 10) {
                Image(systemName: ofAge ? "checkmark.square.fill" : "square").font(.system(size: 20)).foregroundStyle(ofAge ? JBColor.accent : JBColor.textTertiary)
                Text("I am 16 or older").peText(.subhead)
            }
            .frame(minHeight: JBLayout.hitMin).contentShape(Rectangle())
        }
        .buttonStyle(JBPressStyle(dims: false))
        .accessibilityAddTraits(ofAge ? .isSelected : [])
    }
}

private struct FailureLine: View {
    let text: String?
    var body: some View {
        if let text { Text(text).peText(.subhead, color: JBColor.danger).accessibilityIdentifier("first-run-failure") }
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
            Text("You can add a church team later.").peText(.callout, color: JBColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 12) {
                ChoiceRow(icon: "user", title: "Just me", detail: "Your own songs, practice and stage mode. No account needed.", id: "choice-just-me", action: justMe)
                ChoiceRow(icon: "users", title: "With my band", detail: "Shared songs, setlists and a feed for notes.", id: "choice-band") { go(.band) }
                ChoiceRow(icon: "church", title: "With my church team", detail: "Sunday setlists, the rota and the team feed.", id: "choice-church") { go(.create) }
            }
        } bottom: {
            JBButton(title: "Join with a code or link", variant: .secondary, size: .lg, full: true) { go(.join) }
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
                JBIcon(name: icon, size: 22, color: JBColor.accentSoftText).frame(width: 44, height: 44)
                    .background(JBColor.accentSoft, in: RoundedRectangle(cornerRadius: JBRadius.md, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).peText(.headline)
                    Text(detail).peText(.subhead, color: JBColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(JBColor.surfaceCard, in: RoundedRectangle(cornerRadius: JBRadius.card, style: .continuous)).peShadow(.xs)
            .contentShape(RoundedRectangle(cornerRadius: JBRadius.card, style: .continuous))
        }
        .buttonStyle(JBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }
}

private struct JoinStep: View {
    @Environment(AccountModel.self) private var account
    @Environment(\.authorizationController) private var authorization
    @Environment(SignInRequest.self) private var signInRequest
    let back: () -> Void
    let onJoined: () -> Void
    /// After signing in alone; true when the person already belongs to a church, so the app takes over.
    let onSignedIn: (Bool) -> Void
    @State private var code = ""
    @State private var ofAge = false
    @State private var preview: InvitePreviewDTO?
    @State private var checked = false
    @State private var codeFocused = false

    var body: some View {
        StepPage(back: back) {
            Text("Join with a code").peText(.displayL).accessibilityAddTraits(.isHeader)
            Text("Enter the 6-character code your leader sent, or tap their invite link.").peText(.callout, color: JBColor.textSecondary)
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
                .background(JBColor.surfaceCard, in: RoundedRectangle(cornerRadius: JBRadius.card, style: .continuous)).peShadow(.xs)
            } else if !account.isSignedIn {
                AgeCheck(ofAge: $ofAge)
            } else if checked, InviteCode.isComplete(code) {
                Text("That code is not live. Check it, or ask your leader for a new one.").peText(.subhead, color: JBColor.danger)
                    .accessibilityIdentifier("code-not-live")
            }
            FailureLine(text: account.failure)
        } bottom: {
            JBButton(title: account.isSignedIn ? "Join" : "Sign in and join", size: .lg, full: true, action: join).disabled(!canJoin)
            // A returning person on a new phone has no code to enter: signing in brings their church back.
            if !account.isSignedIn {
                JBButton(title: "Sign in", variant: .plain, full: true) {
                    Task { if await signInRequest.signIn(account, authorization) { onSignedIn(account.hasChurch) } }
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
            guard await signInRequest.signIn(account, authorization) else { return }
            if await account.join(code: code) { onJoined() }
        }
    }
}

private struct CreateChurchStep: View {
    @Environment(AccountModel.self) private var account
    @Environment(\.authorizationController) private var authorization
    @Environment(SignInRequest.self) private var signInRequest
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
            JBTextField(label: "Church name", placeholder: "Riverside Church", text: $name).accessibilityIdentifier("church-name")
            JBTextField(label: "Country", placeholder: "Netherlands", text: $country).accessibilityIdentifier("church-country")
            JBTextField(label: "CCLI licence number (optional)", placeholder: "1234567", text: $ccli).keyboardType(.numberPad).accessibilityIdentifier("church-ccli")
            JBTextField(label: "First team", placeholder: "Sunday band", text: $team, helper: "The group you will invite first.").accessibilityIdentifier("church-team")
            AgeCheck(ofAge: $ofAge)
            FailureLine(text: account.failure)
        } bottom: {
            JBButton(title: account.isSignedIn ? "Create church" : "Sign in and create", size: .lg, full: true) {
                Task {
                    let wasSignedIn = account.isSignedIn
                    guard await signInRequest.signIn(account, authorization) else { return }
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
    @Environment(SignInRequest.self) private var signInRequest
    let back: () -> Void
    let onCreated: () -> Void
    let onRestored: () -> Void
    @State private var name = ""
    @State private var part = ""
    @State private var ofAge = false

    var body: some View {
        StepPage(back: back) {
            Text("Start your band").peText(.displayL).accessibilityAddTraits(.isHeader)
            JBTextField(label: "Band name", placeholder: "The Wanderers", text: $name).accessibilityIdentifier("band-name")
            JBTextField(label: "Your part", placeholder: "Drums", text: $part, helper: "Your bandmates join free.").accessibilityIdentifier("band-part")
            AgeCheck(ofAge: $ofAge)
            FailureLine(text: account.failure)
        } bottom: {
            JBButton(title: account.isSignedIn ? "Start band" : "Sign in and start", size: .lg, full: true) {
                Task {
                    let wasSignedIn = account.isSignedIn
                    guard await signInRequest.signIn(account, authorization) else { return }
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
                .peText(.callout, color: JBColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            if let code = account.snapshot?.inviteCode {
                InviteCard(code: code, link: account.inviteLink)
            }
        } bottom: {
            JBButton(title: "Done", size: .lg, full: true) { account.finishInviting() }
        }
    }
}

/// The invite code in the design's hyphenated shape, with a Share button for the link.
struct InviteCard: View {
    let code: String
    let link: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(InviteCode.format(code)).font(JBFont.font(family: .mono, weight: 500, size: 28, relativeTo: .title)).foregroundStyle(JBColor.textPrimary).accessibilityLabel("Invite code \(code.map(String.init).joined(separator: " "))")
                .accessibilityIdentifier("invite-code-value")
            Text("Valid for a week.").peText(.subhead, color: JBColor.textSecondary)
            if let link { ShareLink(item: link) { Text("Share invite link").peText(.body, color: JBColor.accent).frame(minHeight: JBLayout.hitMin, alignment: .leading) } }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(JBColor.surfaceCard, in: RoundedRectangle(cornerRadius: JBRadius.card, style: .continuous)).peShadow(.xs)
    }
}
