import AuthenticationServices
import SwiftUI

enum FirstRunStep: Hashable { case welcome, choose, join, create, invite }

/// First run (PRD 7.3 screens 1 to 4, design WelcomeScreen): Welcome with Sign in with Apple, then Create a church or
/// Join with a code or link, and for a new church the invite. Each step talks to the server through `AccountModel`;
/// once the person belongs to a church the shell takes over.
struct WelcomeScreen: View {
    @Environment(AccountModel.self) private var account
    @Environment(\.authorizationController) private var authorization
    /// Where first run starts when a launch route says so; otherwise it follows the account.
    var start: FirstRunStep?
    @State private var chosen: FirstRunStep?
    @State private var wantsCreate = false

    private var step: FirstRunStep {
        if let chosen { return chosen }
        if let start { return start }
        guard account.snapshot != nil else { return .welcome }
        return account.pendingInviteCode != nil ? .join : .choose
    }

    var body: some View {
        switch step {
        case .welcome: welcome
        case .choose: ChooseStep(go: { chosen = $0 })
        case .join: JoinStep(back: { chosen = .choose }, onJoined: {})
        case .create: CreateChurchStep(back: { chosen = .choose }, onCreated: { chosen = .invite })
        case .invite: InviteStep()
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image("LogoReversed").resizable().scaledToFit().frame(width: 200).padding(.leading, -10)
                .accessibilityLabel("Praise Everywhere")
            Text("Practise this Sunday's lineup, together.").font(PEFont.display(PEText.displayXL.token.size, relativeTo: .largeTitle)).tracking(-0.6)
                .foregroundStyle(PEColor.palette("linen-50")).padding(.top, 28).accessibilityAddTraits(.isHeader)
            Text("Charts in your key, a click at the team's tempo, and a stage view that works without Wi-Fi.")
                .peText(.callout, color: PEColor.palette("green-200")).padding(.top, 14)
            Spacer(minLength: PESpace.s8)
            if let failure = account.failure {
                Text(failure).peText(.subhead, color: PEColor.palette("dawn-300")).padding(.bottom, 12).accessibilityIdentifier("sign-in-failure")
            }
            VStack(spacing: 10) {
                Button { Task { await signIn(thenCreate: false) } } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "apple.logo").font(.system(size: 20, weight: .semibold))
                        Text("Sign in with Apple").font(PEFont.sans(600, 17, relativeTo: .body))
                    }
                    .foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 56).background(.white, in: Capsule()).contentShape(Capsule())
                }
                .buttonStyle(PEPressStyle(dims: false))
                .disabled(account.busy)
                Button { Task { await signIn(thenCreate: true) } } label: {
                    Text("Create a church instead").font(PEFont.sans(600, 16, relativeTo: .callout)).foregroundStyle(PEColor.palette("sprout-300"))
                        .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(PEPressStyle())
                .disabled(account.busy)
            }
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, 28).padding(.top, 72).padding(.bottom, PESpace.s8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PEColor.palette("green-800"))
        .environment(\.colorScheme, .dark)
    }

    /// Apple's sheet, then the server. A test run (`-peTestSignIn`) uses the test server's sign-in instead of Apple's sheet.
    private func signIn(thenCreate: Bool) async {
        if let test = LaunchState.testSignIn {
            await account.signInForTest(id: test.id, name: test.name)
        } else {
            do {
                guard let credential = try await AppleSignIn.request(using: authorization) else { return }
                await account.signIn(identityToken: credential.identityToken, displayName: credential.displayName)
            } catch {
                account.failure = error.localizedDescription
                return
            }
        }
        guard account.failure == nil, account.snapshot != nil, !account.hasChurch else { return }
        chosen = thenCreate ? .create : account.pendingInviteCode != nil ? .join : .choose
    }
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

/// Create or join (PRD 7.3 screen 2).
private struct ChooseStep: View {
    @Environment(AccountModel.self) private var account
    let go: (FirstRunStep) -> Void

    var body: some View {
        StepPage(back: nil) {
            Text("Welcome, \(account.snapshot?.user.displayName ?? "friend")").peText(.displayL).accessibilityAddTraits(.isHeader)
            Text("Join your team with a code or link from your leader, or start a church of your own.").peText(.callout, color: PEColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        } bottom: {
            PEButton(title: "Join with a code or link", size: .lg, full: true) { go(.join) }
            PEButton(title: "Create a church", variant: .secondary, size: .lg, full: true) { go(.create) }
            PEButton(title: "Sign out", variant: .plain, full: true) { account.signOut() }
        }
    }
}

private struct JoinStep: View {
    @Environment(AccountModel.self) private var account
    let back: () -> Void
    let onJoined: () -> Void
    @State private var code = ""
    @State private var ofAge = false
    @State private var preview: InvitePreviewDTO?
    @State private var checked = false
    @FocusState private var codeFocused: Bool

    var body: some View {
        StepPage(back: back) {
            Text("Join your team").peText(.displayL).accessibilityAddTraits(.isHeader)
            Text("Enter the 6-character code your leader sent, or tap their invite link.").peText(.callout, color: PEColor.textSecondary)
                // Keeps both lines when the keyboard takes the page's height.
                .fixedSize(horizontal: false, vertical: true)
            PETextField(label: "Invite code", placeholder: "RVS-4K2", text: $code, mono: true)
                .focused($codeFocused)
                .textInputAutocapitalization(.characters).autocorrectionDisabled().keyboardType(.asciiCapable)
                .accessibilityIdentifier("invite-code")
                // Formatting in a separate pass, not in the binding's setter, is what the text field redraws.
                .onChange(of: code) { _, typed in let shaped = InviteCode.format(typed); if shaped != typed { code = shaped } }
                // The keyboard's return key joins too, so nobody has to find the button under the keyboard.
                .submitLabel(.join).onSubmit { if canJoin { join() } }
            if let preview {
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(preview.churchName) · \(preview.teamName)").peText(.headline)
                    AgeCheck(ofAge: $ofAge)
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(PEColor.surfaceCard, in: RoundedRectangle(cornerRadius: PERadius.card, style: .continuous)).peShadow(.xs)
            } else if checked, InviteCode.isComplete(code) {
                Text("That code is not live. Check it, or ask your leader for a new one.").peText(.subhead, color: PEColor.danger)
                    .accessibilityIdentifier("code-not-live")
            }
            FailureLine(text: account.failure)
        } bottom: {
            PEButton(title: "Join", size: .lg, full: true, action: join).disabled(!canJoin)
        }
        .onAppear {
            account.failure = nil
            if let pending = account.pendingInviteCode { code = pending } else { codeFocused = true }
        }
        .task(id: code) {
            preview = nil; checked = false
            guard InviteCode.isComplete(code) else { return }
            preview = await account.preview(code: code)
            checked = true
        }
    }

    private var canJoin: Bool { preview != nil && ofAge && !account.busy }

    private func join() { Task { if await account.join(code: code) { onJoined() } } }
}

private struct CreateChurchStep: View {
    @Environment(AccountModel.self) private var account
    let back: () -> Void
    let onCreated: () -> Void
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
            PEButton(title: "Create church", size: .lg, full: true) {
                Task { if await account.createChurch(name: name, country: country, ccli: ccli, team: team) { onCreated() } }
            }
            .disabled(!ready || account.busy)
        }
        .onAppear { account.failure = nil }
    }

    private var ready: Bool {
        ofAge && ![name, country, team].contains { $0.trimmingCharacters(in: .whitespaces).isEmpty }
    }
}

/// After creating a church: the team's invite code and link (PRD 7.3 screen 3, "Next: invite").
private struct InviteStep: View {
    @Environment(AccountModel.self) private var account

    var body: some View {
        StepPage(back: nil) {
            Text("Invite your team").peText(.displayL).accessibilityAddTraits(.isHeader)
            Text("\(account.snapshot?.church?.name ?? "Your church") is ready. Share this code or link with your team.")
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
