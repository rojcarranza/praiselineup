import AuthenticationServices
import Domain
import SwiftUI

/// First run (PRD 7.3 screens 1 to 4): Welcome with no sign-in, How will you play? (Just me, a church team or a code), then
/// Create a church or Join with a code. Signing in (Apple or Google, `SignInSheet`) moves to the step that creates or joins. Just me needs no account.
/// A Just me player who later starts or joins a group comes back here from Practice or Groups; `FirstRunFlow` holds the page and decides where Back goes.
struct WelcomeScreen: View {
    @Environment(AccountModel.self) private var account
    @Environment(Store.self) private var store
    @Environment(DisplaySettings.self) private var settings
    @Environment(\.authorizationController) private var authorization
    /// The page `FirstRunFlow` has up; `.closed` with no identity yet reads as Welcome.
    let page: FirstRunFlow.Page
    /// Every move goes to the flow as an event, which decides the next page.
    let send: (FirstRunFlow.Event) -> Void
    /// One sign-in sheet for every step, shown over first run in the app's own light or dark.
    @State private var signInRequest = SignInRequest()

    var body: some View {
        steps
            .signInSheet(signInRequest)
            .environment(signInRequest)
            .environment(\.sendFirstRun, { send($0) })
    }

    @ViewBuilder private var steps: some View {
        switch page {
        case .closed, .welcome: welcome
        case .choose:
            // Signed in with the group list unread (the read failed): retry before asking how the person will play, so Create never makes a second group.
            if account.isLoadingGroups {
                ReadingGroupsStep(back: { send(.back) })
            } else {
                ChooseStep(back: { send(.back) }, go: { send(.chose($0)) }, justMe: { send(.justMe) })
            }
        case .instrument:
            InstrumentStep(
                back: { send(.back) },
                pick: { answer in
                    if let answer { answer.apply(to: settings) }
                    send(.justMe)
                })
        case .join(let code):
            JoinStep(
                code: code, back: { send(.back) }, onJoined: { if let id = account.snapshot?.church?.id { send(.joined(id)) } },
                onSignedIn: { send(.signedIn(hasGroups: $0)) }
            )
            .keepsDraft(DraftKey(.form("invite code")))
        case .create(let kind):
            if kind == .band { StartBandStep(back: { send(.back) }, send: send) } else { CreateGroupStep(back: { send(.back) }, send: send) }
        case .made(let id): MadeStep(id: id, back: { send(.back) }, send: send)
        case .invite: InviteStep { send(.done) }
        }
    }

    /// Signing in from Welcome: a person with groups lands in the app (RootView ends first run); one with none goes on to choose.
    private func signIn() {
        Task {
            if await signInRequest.signIn(account, authorization, existingOnly: true) { send(.signedIn(hasGroups: account.hasChurch)) }
        }
    }

    /// The page scrolls where its words do not fit the screen, as at the largest text sizes on an iPhone, so every word stays whole
    /// (issue #256); where they fit, the column is the screen's height and the buttons sit at its foot.
    private var welcome: some View {
        GeometryReader { screen in
            ScrollView {
                welcomeColumn
                    .frame(maxWidth: 560)
                    .padding(.horizontal, 28).padding(.top, 72).padding(.bottom, PLSpace.s8)
                    .frame(maxWidth: .infinity, minHeight: screen.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(PLColor.palette("green-950"))
        // Another page's failed request (a join, a create) is not Welcome's to show; Welcome's own sign-in failure still shows.
        .onAppear { account.failure = nil }
        .environment(\.colorScheme, .dark)
        // The page is dark whatever the app's look, so the clock, signal and battery above it draw light too; otherwise, with Appearance on
        // Light, they followed the app's look and drew black on the green (issue #291). The pages after Welcome leave the bar to the app.
        .toolbarColorScheme(.dark, for: .statusBar)
    }

    private var welcomeColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The songbook mark starts about 3pt inside the lockup's box, so -3 lines its left edge up with the text below.
            Image("LogoReversed").resizable().scaledToFit().frame(width: 200).padding(.leading, -3)
                .accessibilityLabel("PraiseLineup")
            // The design's line under the mark (type-tagline, #C9D6CB); the full verse lives in a church group's Team feed.
            Text("Make a joyful noise.").font(PLFont.display(20, italic: true, relativeTo: .title3))
                .foregroundStyle(Color(red: 0xC9 / 255, green: 0xD6 / 255, blue: 0xCB / 255)).padding(.top, 10)
                .accessibilityIdentifier("welcome-tagline")
            Text("Your songs, in your key, ready to play.").font(PLFont.display(PLText.displayXL.token.size, relativeTo: .largeTitle)).tracking(-0.9)
                .foregroundStyle(PLColor.palette("sprout-400")).padding(.top, 34).accessibilityAddTraits(.isHeader)
            Text("Charts, a click and a stage view that works without Wi-Fi. For you, your band or your church team.")
                .plText(.callout, color: PLColor.palette("green-200")).padding(.top, 14)
            Spacer(minLength: PLSpace.s8)
            VStack(spacing: 10) {
                Button {
                    send(.chose(.choose))
                } label: {
                    // A label that needs a second line centres it, here clear of the capsule's round ends.
                    Text("Get started").font(PLFont.sans(700, 17, relativeTo: .body)).multilineTextAlignment(.center)
                        .foregroundStyle(PLColor.palette(WelcomeGetStartedStyle.text))
                        .padding(.horizontal, PLSpace.s5).padding(.vertical, PLSpace.s2).frame(maxWidth: .infinity, minHeight: 56)
                        .background(PLColor.palette(WelcomeGetStartedStyle.fill), in: Capsule()).contentShape(Capsule())
                }
                .buttonStyle(PLPressStyle(dims: false))
                Button {
                    send(.chose(.join))
                } label: {
                    Text("I have an invite code").font(PLFont.sans(600, 16, relativeTo: .callout)).multilineTextAlignment(.center).foregroundStyle(
                        PLColor.palette("sprout-300")
                    )
                    .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(PLPressStyle())
                // A returning person (a new phone, a reinstall) signs in here and their groups come back; nothing is created.
                Button {
                    signIn()
                } label: {
                    Text("I already have an account").font(PLFont.sans(600, 16, relativeTo: .callout)).multilineTextAlignment(.center).foregroundStyle(
                        PLColor.palette("sprout-300")
                    )
                    .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(PLPressStyle())
                .disabled(account.busy)
                .accessibilityIdentifier("welcome-sign-in")
                if let failure = account.failure {
                    Text(failure).plText(.subhead, color: PLColor.danger).accessibilityIdentifier("first-run-failure")
                }
            }
        }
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
    @Environment(AccountModel.self) private var account
    @Environment(SignInRequest.self) private var signInRequest
    @Environment(\.authorizationController) private var authorization
    @Environment(\.sendFirstRun) private var send
    @Environment(Drafts.self) private var drafts: Drafts?
    @State private var deleting = false
    @State private var signingOut = false
    @State private var deleteFailure: String?

    /// Who is signed in, when a sign-in found no group (PLS-265): the way out of an account made by mistake.
    private var signedInStrip: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(account.snapshot?.signedInWith == .google ? "Signed in with Google" : "Signed in with Apple")
                .plText(.subhead, color: PLColor.textSecondary).accessibilityIdentifier("first-run-signed-in")
            HStack(spacing: 16) {
                Button {
                    if drafts?.held.isEmpty == false { signingOut = true } else { signOutHere() }
                } label: {
                    Text("Sign out").plText(.subhead, color: PLColor.accent).frame(minHeight: PLLayout.hitMin).contentShape(Rectangle())
                }
                .buttonStyle(PLPressStyle()).accessibilityIdentifier("first-run-sign-out")
                .accountExitQuestion(.signOut, isPresented: $signingOut)
                Button {
                    deleting = true
                } label: {
                    Text("Delete this account").plText(.subhead, color: PLColor.danger).frame(minHeight: PLLayout.hitMin).contentShape(Rectangle())
                }
                .buttonStyle(PLPressStyle()).accessibilityIdentifier("first-run-delete")
                .accountExitQuestion(.delete(failure: $deleteFailure), isPresented: $deleting)
            }
        }
    }

    /// Sign out deletes nothing here: the person is signed out and the sign-in sheet opens for the other account.
    private func signOutHere() {
        Task {
            await account.signOut(.keepSongs)
            // The page stays put through the sign-out (there was no group to lose); the new sign-in moves it: an account with groups opens, one without goes on to Choose from Welcome or Join and keeps a Create form.
            if await signInRequest.signIn(account, authorization, existingOnly: true) { send(.signedIn(hasGroups: account.hasChurch)) }
        }
    }

    var body: some View {
        // The bottom button stays above the keyboard; the rest of the page scrolls under it.
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let back {
                    Button(action: back) {
                        HStack(spacing: 2) {
                            PLIcon(name: "chevron-left", size: 22, color: PLColor.accent)
                            Text("Back").plText(.body, color: PLColor.accent)
                        }
                        .frame(minHeight: PLLayout.hitMin).contentShape(Rectangle())
                    }
                    .buttonStyle(PLPressStyle())
                }
                if back != nil, account.isSignedIn, !account.hasChurch { signedInStrip }
                content()
            }
            .frame(maxWidth: 560).padding(.horizontal, 24).padding(.top, 60)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10, content: bottom)
                .frame(maxWidth: 560).padding(.horizontal, 24).padding(.top, PLSpace.s6).padding(.bottom, PLSpace.s8)
                .frame(maxWidth: .infinity)
                .background(PLColor.bgApp)
        }
        .background(PLColor.bgApp)
        .accountDeleteFailure($deleteFailure)
        .asksForName(account)
    }
}

/// The 16 or older line (PRD Q6). Starts unchecked: the server records it when the person creates or joins.
private struct AgeCheck: View {
    @Binding var ofAge: Bool

    var body: some View {
        Button {
            ofAge.toggle()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: ofAge ? "checkmark.square.fill" : "square").font(.system(size: 20)).foregroundStyle(
                    ofAge ? PLColor.accent : PLColor.textTertiary)
                Text("I am 16 or older").plText(.subhead)
            }
            .frame(minHeight: PLLayout.hitMin).contentShape(Rectangle())
        }
        .buttonStyle(PLPressStyle(dims: false))
        .accessibilityAddTraits(ofAge ? .isSelected : [])
    }
}

private struct FailureLine: View {
    let text: String?
    var body: some View {
        if let text { Text(text).plText(.subhead, color: PLColor.danger).accessibilityIdentifier("first-run-failure") }
    }
}

/// How will you play? (PRD 7.3 screen 2). Just me starts at once, with no account. Starting a band joins this list with bands (piece 7).
private struct ChooseStep: View {
    let back: () -> Void
    let go: (FirstRunStep) -> Void
    let justMe: () -> Void

    var body: some View {
        StepPage(back: back) {
            Text("How will you play?").plText(.displayL).accessibilityAddTraits(.isHeader)
            Text("You can add a band or a church team later.").plText(.callout, color: PLColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 12) {
                ChoiceRow(
                    icon: "user", title: "Just me", detail: "Your own songs, practice and stage mode. No account needed.", id: "choice-just-me", action: justMe)
                ChoiceRow(icon: "users", title: "With my band", detail: "Shared songs, setlists and a feed for notes.", id: "choice-band") { go(.band) }
                ChoiceRow(icon: "church", title: "With my church team", detail: "Sunday setlists, the rota and the team feed.", id: "choice-church") {
                    go(.create)
                }
            }
        } bottom: {
            PLButton(title: "Join with a code or link", variant: .secondary, size: .lg, full: true) { go(.join) }
        }
    }
}

/// Shown instead of How will you play? while a signed-in person's groups could not be read: Try again reads them, and what they have opens.
private struct ReadingGroupsStep: View {
    let back: () -> Void
    @Environment(AccountModel.self) private var account

    var body: some View {
        StepPage(back: back) {
            Text("Could not read your groups").plText(.displayL).accessibilityAddTraits(.isHeader)
            Text("PraiseLineup could not reach the server to see which groups you are in. Try again before you choose how to play, so nothing is made twice.")
                .plText(.callout, color: PLColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            FailureLine(text: account.failure)
        } bottom: {
            PLButton(title: "Try again", size: .lg, full: true) { Task { await account.loadGroups() } }
                .disabled(account.busy).accessibilityIdentifier("groups-try-again")
        }
    }
}

/// What do you play? (PLS-435): one tap saves My part and the chord diagrams' instrument and opens Practice; Skip opens Practice and saves nothing.
private struct InstrumentStep: View {
    let back: () -> Void
    let pick: (InstrumentAnswer?) -> Void

    var body: some View {
        StepPage(back: back) {
            Text("What do you play?").plText(.displayL).accessibilityAddTraits(.isHeader)
            Text("PraiseLineup sets up your charts to match. You can change this in Settings.").plText(.callout, color: PLColor.textSecondary).fixedSize(
                horizontal: false, vertical: true)
            VStack(spacing: 10) {
                ForEach(InstrumentAnswer.allCases) { answer in
                    Button {
                        pick(answer)
                    } label: {
                        Text(String(localized: answer.title)).plText(.headline)
                            .frame(maxWidth: .infinity, alignment: .leading).frame(minHeight: PLLayout.hitMin)
                            .padding(.horizontal, 14).padding(.vertical, 6)
                            .background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous)).plShadow(.xs)
                            .contentShape(RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous))
                    }
                    .buttonStyle(PLPressStyle())
                    .accessibilityIdentifier("instrument-\(answer.rawValue)")
                }
            }
        } bottom: {
            PLButton(title: "Skip", variant: .secondary, size: .lg, full: true) { pick(nil) }
                .accessibilityIdentifier("instrument-skip")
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
                PLIcon(name: icon, size: 22, color: PLColor.accentSoftText).frame(width: 44, height: 44)
                    .background(PLColor.accentSoft, in: RoundedRectangle(cornerRadius: PLRadius.md, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).plText(.headline)
                    Text(detail).plText(.subhead, color: PLColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous)).plShadow(.xs)
            .contentShape(RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous))
        }
        .buttonStyle(PLPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }
}

private struct JoinStep: View {
    @Environment(AccountModel.self) private var account
    @Environment(\.authorizationController) private var authorization
    @Environment(SignInRequest.self) private var signInRequest
    /// The code the flow holds: the field follows it, so a second invite link replaces the first.
    let incoming: String
    let back: () -> Void
    let onJoined: () -> Void
    /// After signing in alone; true when the person already belongs to a church, so the app takes over.
    let onSignedIn: (Bool) -> Void
    @Environment(\.draft) private var kept
    @Drafted private var code: String

    init(code: String, back: @escaping () -> Void, onJoined: @escaping () -> Void, onSignedIn: @escaping (Bool) -> Void) {
        incoming = code
        self.back = back
        self.onJoined = onJoined
        self.onSignedIn = onSignedIn
        _code = Drafted(wrappedValue: code, "code")
    }
    @State private var ofAge = false
    /// What the code now typed opens, once looked up; both are cleared the moment the code or the sign-in changes.
    @State private var preview: InvitePreviewDTO?
    @State private var checked = false
    @State private var lookupFailed = false
    /// Try again after a lookup that could not be made.
    @State private var attempt = 0
    @State private var codeFocused = false

    var body: some View {
        // The lookup's answer shows under the field, where the keyboard and the bottom button cover it: the page scrolls it into view.
        ScrollViewReader { page in
            StepPage(back: back) {
                Text("Join with a code").plText(.displayL).accessibilityAddTraits(.isHeader)
                Text("Enter the 6-character code your leader sent, or tap their invite link.").plText(.callout, color: PLColor.textSecondary)
                    // Keeps both lines when the keyboard takes the page's height.
                    .fixedSize(horizontal: false, vertical: true)
                // The keyboard's return key joins too, so nobody has to find the button under the keyboard.
                InviteCodeField(code: $code, focused: $codeFocused) { if canJoin { join() } }
                if let preview {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(preview.kind == .band ? "\(preview.churchName) · Band" : "\(preview.churchName) · \(preview.teamName)").plText(.headline)
                        AgeCheck(ofAge: $ofAge)
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous)).plShadow(.xs)
                    .id(Self.answer)
                } else if !account.isSignedIn {
                    AgeCheck(ofAge: $ofAge)
                } else if lookupFailed, InviteCode.isComplete(code) {
                    Text("PraiseLineup could not check that code. Check your connection and try again.").plText(.subhead, color: PLColor.danger)
                        .accessibilityIdentifier("code-offline").id(Self.answer)
                } else if checked, InviteCode.isComplete(code) {
                    Text("That code is not live. Check it, or ask your leader for a new one.").plText(.subhead, color: PLColor.danger)
                        .accessibilityIdentifier("code-not-live").id(Self.answer)
                }
                FailureLine(text: account.failure)
            } bottom: {
                // After a lookup that could not be made the bottom button is the retry, so the keyboard cannot hide it.
                if lookupFailed, account.isSignedIn, InviteCode.isComplete(code) {
                    PLButton(title: "Try again", size: .lg, full: true) { attempt += 1 }
                } else {
                    PLButton(title: account.isSignedIn ? "Join" : "Sign in and join", size: .lg, full: true, action: join).disabled(!canJoin)
                }
                // A returning person on a new phone has no code to enter: signing in brings their church back.
                if !account.isSignedIn {
                    PLButton(title: "Sign in", variant: .plain, full: true) {
                        Task { if await signInRequest.signIn(account, authorization, existingOnly: true) { onSignedIn(account.hasChurch) } }
                    }
                    .disabled(account.busy)
                }
            }
            .onAppear {
                account.failure = nil
                // A tapped link's code takes the place of one typed before.
                if incoming.isEmpty { codeFocused = true } else { code = incoming }
            }
            .onChange(of: incoming) { _, link in if !link.isEmpty { code = link } }
            // The lookup runs for the code and the sign-in together, so signing in (or a failed join after it) looks the code up again.
            .task(id: CodeLookup(code: code, signedIn: account.isSignedIn, attempt: attempt)) {
                preview = nil
                checked = false
                lookupFailed = false
                let asked = code
                guard InviteCode.isComplete(asked), account.isSignedIn else { return }
                let answer = await account.checkInvite(code: asked)
                // An answer for a code that is no longer the one typed is dropped.
                guard !Task.isCancelled, asked == code else { return }
                // The code is whole and answered, so the keyboard goes: it and the bottom button would cover the answer, and the page
                // cannot scroll it into view while the keyboard is up.
                codeFocused = false
                switch answer {
                case .live(let found): preview = found
                case .notLive: checked = true
                case .unreachable: lookupFailed = true
                }
            }
            .onChange(of: [preview != nil, checked, lookupFailed]) { _, shown in
                if shown.contains(true) { withAnimation { page.scrollTo(Self.answer, anchor: .bottom) } }
            }
        }
    }

    private static let answer = "join-code-answer"

    private struct CodeLookup: Equatable {
        var code: String
        var signedIn: Bool
        var attempt: Int
    }

    /// The server shows what a code opens only to a signed-in person, so before sign-in the code's shape is all that is checked.
    private var canJoin: Bool { (account.isSignedIn ? preview != nil : InviteCode.isComplete(code)) && ofAge && !account.busy }

    private func join() {
        Task {
            guard await signInRequest.signIn(account, authorization), await account.ensureName() else { return }
            guard await account.join(code: code) else { return }
            kept?.done()
            onJoined()
        }
    }
}

private struct CreateGroupStep: View {
    @Environment(AccountModel.self) private var account
    @Environment(\.authorizationController) private var authorization
    @Environment(SignInRequest.self) private var signInRequest
    let back: () -> Void
    /// Signing in found groups this person already has: they open, nothing is created. A group made moves first run on (`FirstRunFlow`).
    let send: (FirstRunFlow.Event) -> Void
    @State private var name = ""
    @State private var country = Locale.current.localizedString(forRegionCode: Locale.current.region?.identifier ?? "") ?? ""
    @State private var ccli = ""
    @State private var team = "Sunday band"
    @State private var ofAge = false

    var body: some View {
        StepPage(back: back) {
            Text("Create a church").plText(.displayL).accessibilityAddTraits(.isHeader)
            PLTextField(label: "Church name", placeholder: "New Life Church", text: $name).accessibilityIdentifier("church-name")
            PLTextField(label: "Country", placeholder: "Netherlands", text: $country).accessibilityIdentifier("church-country")
            PLTextField(label: "CCLI licence number (optional)", placeholder: "1234567", text: $ccli).keyboardType(.numberPad).accessibilityIdentifier(
                "church-ccli")
            PLTextField(label: "First team", placeholder: "Sunday band", text: $team, helper: "The group you will invite first.").accessibilityIdentifier(
                "church-team")
            AgeCheck(ofAge: $ofAge)
            FailureLine(text: account.failure)
        } bottom: {
            PLButton(title: account.isSignedIn ? "Create church" : "Sign in and create", size: .lg, full: true) {
                Task {
                    let wasSignedIn = account.isSignedIn
                    guard await signInRequest.signIn(account, authorization), await account.ensureName() else { return }
                    let ok = await account.createGroup(name: name, country: country, ccli: ccli, team: team, freshSignIn: !wasSignedIn)
                    FirstRunMade.report(ok, account: account, send: send)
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
    let send: (FirstRunFlow.Event) -> Void
    @State private var name = ""
    @State private var part = ""
    @State private var ofAge = false

    var body: some View {
        StepPage(back: back) {
            Text("Start your band").plText(.displayL).accessibilityAddTraits(.isHeader)
            PLTextField(label: "Band name", placeholder: "The Wanderers", text: $name).accessibilityIdentifier("band-name")
            PLTextField(label: "Your part", placeholder: "Drums", text: $part, helper: "Your bandmates join free.").accessibilityIdentifier("band-part")
            AgeCheck(ofAge: $ofAge)
            FailureLine(text: account.failure)
        } bottom: {
            PLButton(title: account.isSignedIn ? "Start band" : "Sign in and start", size: .lg, full: true) {
                Task {
                    let wasSignedIn = account.isSignedIn
                    guard await signInRequest.signIn(account, authorization), await account.ensureName() else { return }
                    let ok = await account.createBand(name: name, part: part, freshSignIn: !wasSignedIn)
                    FirstRunMade.report(ok, account: account, send: send)
                }
            }
            .disabled(!ready || account.busy)
        }
        .onAppear { account.failure = nil }
    }

    private var ready: Bool { ofAge && !name.trimmingCharacters(in: .whitespaces).isEmpty }
}

/// What a create attempt tells first run: the group is made and loaded, made but not loaded (Try again), or nothing was made.
enum FirstRunMade {
    @MainActor static func report(_ ok: Bool, account: AccountModel, send: (FirstRunFlow.Event) -> Void) {
        if ok, let id = account.snapshot?.church?.id {
            send(.groupMade(id))
            send(.groupLoaded)
        } else if let made = account.madeGroup {
            send(.groupMade(made.id))
            send(.loadFailed)
        } else if !ok, account.hasChurch, account.failure == nil {
            // Signing in, or reading the groups a failed read left unread, found groups this person already has: they open, nothing was created.
            send(.signedIn(hasGroups: true))
        }
    }
}

/// The group is made on the server and this phone could not load it. Try again loads it; nothing here makes a second group.
private struct MadeStep: View {
    @Environment(AccountModel.self) private var account
    let id: UUID
    let back: () -> Void
    let send: (FirstRunFlow.Event) -> Void

    var body: some View {
        StepPage(back: back) {
            Text("Your group is made").plText(.displayL).accessibilityAddTraits(.isHeader)
            Text("It could not be opened on this \(plDeviceName) yet. Check your connection and try again. Nothing is made twice.")
                .plText(.callout, color: PLColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            FailureLine(text: account.failure)
        } bottom: {
            PLButton(title: "Try again", size: .lg, full: true) {
                Task {
                    if await account.loadMadeGroup() {
                        send(.groupMade(id))
                        send(.groupLoaded)
                    } else {
                        send(.loadFailed)
                    }
                }
            }
            .disabled(account.busy).accessibilityIdentifier("made-try-again")
        }
    }
}

/// After creating a church: the team's invite code and link (PRD 7.3 screen 3, "Next: invite").
private struct InviteStep: View {
    @Environment(AccountModel.self) private var account
    let done: () -> Void

    /// Whole sentences, so each language puts the group's name and kind where its grammar wants them.
    private func inviteReady(band: Bool, name: String?) -> String {
        switch (band, name) {
        case (true, let name?): String(localized: "\(name) is ready. Share this code or link with your band.")
        case (false, let name?): String(localized: "\(name) is ready. Share this code or link with your team.")
        case (true, nil): String(localized: "Your band is ready. Share this code or link with your band.")
        case (false, nil): String(localized: "Your church is ready. Share this code or link with your team.")
        }
    }

    var body: some View {
        StepPage(back: nil) {
            let band = account.snapshot?.church?.kind == .band
            Text(band ? "Invite your band" : "Invite your team").plText(.displayL).accessibilityAddTraits(.isHeader)
            Text(verbatim: inviteReady(band: band, name: account.snapshot?.church?.name))
                .plText(.callout, color: PLColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            if let code = account.snapshot?.inviteCode {
                InviteCard(code: code, link: account.inviteLink)
            }
        } bottom: {
            PLButton(title: "Done", size: .lg, full: true, action: done)
        }
    }
}

/// The invite code in the design's hyphenated shape, with a Share button for the link.
struct InviteCard: View {
    let code: String
    let link: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(InviteCode.format(code)).font(PLFont.font(family: .mono, weight: 500, size: 28, relativeTo: .title)).foregroundStyle(PLColor.textPrimary)
                .accessibilityLabel("Invite code \(code.map(String.init).joined(separator: " "))")
                .accessibilityIdentifier("invite-code-value")
            Text("Valid for a week.").plText(.subhead, color: PLColor.textSecondary)
            if let link {
                ShareLink(item: link) { Text("Share invite link").plText(.body, color: PLColor.accent).frame(minHeight: PLLayout.hitMin, alignment: .leading) }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.card, style: .continuous)).plShadow(.xs)
    }
}

/// Sends an event to the first-run flow from a page that has no flow of its own (the signed-in strip's Sign out).
private struct SendFirstRunKey: EnvironmentKey { static let defaultValue: @MainActor (FirstRunFlow.Event) -> Void = { _ in } }

extension EnvironmentValues {
    fileprivate var sendFirstRun: @MainActor (FirstRunFlow.Event) -> Void {
        get { self[SendFirstRunKey.self] }
        set { self[SendFirstRunKey.self] = newValue }
    }
}
