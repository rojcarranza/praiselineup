import Domain
import StarterSongs
import SwiftUI

enum SettingsRoute: Hashable {
    case root, profile, libraryLooks, notifications, stageFocus, contactAndPrivacy, privacyPolicy, ownerAdmin, gallery
    case group(GalleryGroup)

    @MainActor @ViewBuilder static func destination(_ route: SettingsRoute) -> some View {
        switch route {
        case .root: SettingsScreen()
        case .profile: ProfileScreen()
        case .libraryLooks: LibraryLooksScreen()
        case .notifications: NotificationsScreen()
        case .stageFocus: StageFocusSetupScreen()
        case .contactAndPrivacy: ContactPrivacyScreen()
        case .privacyPolicy: PrivacyPolicyScreen()
        case .ownerAdmin: OwnerAdminScreen()
        case .gallery: GalleryScreen()
        case .group(let g): GalleryGroupScreen(group: g)
        }
    }
}

struct SettingsScreen: View {
    @Environment(DisplaySettings.self) private var settings
    @Environment(Store.self) private var store
    @Environment(AccountModel.self) private var account
    @Environment(SyncEngine.self) private var sync
    @Environment(CalendarSync.self) private var calendar
    @Environment(PushModel.self) private var push
    @Environment(PlusModel.self) private var plus
    @Environment(AppStatusModel.self) private var appStatus
    @Environment(\.authorizationController) private var authorization
    @State private var showPlus = false
    @State private var handingOver = false
    @State private var renaming = false
    @State private var namingLibrary = false
    @State private var removing = false
    @State private var signingOut = false
    @State private var confirmingDelete = false
    @State private var startingOver = false
    @State private var deleteFailure: String?
    @Environment(\.openFirstRun) private var openFirstRun
    @Environment(\.openURL) private var openURL
    @State private var signInRequest = SignInRequest()
    @Environment(\.webAuthenticationSession) private var webAuthentication
    @State private var linkProblem: String?

    private var churchFooter: String {
        store.account?.church?.role == .churchAdmin
            ? (store.words.isBand
                ? String(
                    localized:
                        "Handing over makes another member the band's leader and you a leader. Deleting your account needs a band you lead to have another admin first."
                )
                : String(
                    localized:
                        "Handing over makes another member the church admin and you a leader. Deleting your account needs a church you lead to have another admin first."
                ))
            : store.account == nil
                ? String(localized: "You have no account, so nothing of yours is on the server. Start over erases this \(plDeviceName) and shows Welcome.")
                : "Deleting your account removes you from the server."
    }

    private var syncGroup: some View {
        let waiting = store.changesToSend
        let title: String =
            switch sync.status.outcome {
            case .idle where sync.status.isRunning: "Syncing"
            case .idle where store.openGroupBlocked: "Group blocked"
            case .offline: "Offline"
            case .updateRequired: "Update the app"
            case .failed: "Could not sync"
            case .idle: waiting == 0 ? "Up to date" : "Waiting to send"
            }
        var lines: [String] = []
        if store.openGroupBlocked {
            lines.append(String(localized: "The owner blocked this group. Your changes stay on this \(plDeviceName) and are not sent while it is blocked."))
        } else if waiting > 0 {
            lines.append(String(localized: "\(waiting) changes on this device, sent when you are online"))
        }
        if let at = store.lastSyncedAt { lines.append(String(localized: "Last synced \(at.formatted(date: .omitted, time: .shortened))")) }
        if case .failed(let message) = sync.status.outcome { lines.append(message) }
        if case .updateRequired(let minimum) = sync.status.outcome {
            lines.append(
                minimum.map { String(localized: "This version is too old to sync. Update PraiseLineup to \($0) or later.") }
                    ?? String(localized: "This version is too old to sync. Update PraiseLineup."))
        }
        if let refusal = store.lastRefusal { lines.append(String(localized: "The server did not take a change: \(refusal)")) }
        return PLListGroup(header: "Sync", footer: "Everything you change is saved on this device first, so the app works with no signal.") {
            PLListRow(icon: "refresh-cw", tile: .sky, title: title, subtitle: lines.isEmpty ? nil : lines.joined(separator: " · "))
                .accessibilityIdentifier("sync-status")
            PLListRow(title: "Sync now", action: { Task { await sync.syncNow() } })
        }
    }

    /// The switch off means only the Songbook songs the person picked, not none (PLS-923).
    private var songbookFooter: String {
        let count = SampleGroup.allStarters.count
        return String(
            localized: "\(count) songs come with the app. On, every one is in your lists; off, only the ones you pick. The switch follows your sign-in.")
    }

    var body: some View {
        @Bindable var settings = settings
        ScrollView {
            VStack(spacing: 22) {
                PLListGroup {
                    let subtitle =
                        store.isJustMe ? (store.account == nil ? "Just me · Not signed in" : "Just me") : "\(store.churchName) · \(store.me.roleLabel)"
                    if store.account == nil {
                        // Not signed in there is no profile to open: the row only says who this is, as it always did.
                        PLListRow(look: store.isJustMe ? nil : store.openLook, title: store.me.name, subtitle: subtitle)
                            .accessibilityIdentifier("settings-profile")
                    } else {
                        NavigationLink(value: PageRoute.settings(.profile)) {
                            // While the name is the server's "Member" the row asks for one; a name is shown as the person typed it.
                            PLListRow(
                                avatar: store.me.name, avatarID: store.account?.user.id,
                                title: store.needsName ? String(localized: "Add your name") : store.me.name, subtitle: subtitle, accessory: .chevron,
                                verbatim: !store.needsName)
                        }
                        .buttonStyle(PLRowPressStyle())
                        .accessibilityIdentifier("settings-profile")
                    }
                }
                if store.account == nil {
                    // A Just me player has no account (PLS-265): signing in brings back their groups and Plus sync; an unknown sign-in makes nothing.
                    PLListGroup(header: "Sign in", footer: "Signing in brings back your groups and syncs your own songs. It makes no new account.") {
                        PLListRow(
                            icon: "user", tile: .sky, title: "Not signed in", subtitle: "Sign in with Apple or Google", accessory: .chevron,
                            action: {
                                Task { _ = await signInRequest.signIn(account, authorization, existingOnly: true) }
                            }
                        )
                        .accessibilityIdentifier("settings-sign-in")
                    }
                }
                if store.isJustMe {
                    PLListGroup(header: "Groups", footer: "A band, a church team or a code. Your own songs stay yours.") {
                        PLListRow(icon: "users", tile: .sky, title: "Start or join a group", accessory: .chevron, action: { openFirstRun(.choose) })
                            .accessibilityIdentifier("start-or-join-group")
                    }
                }
                let inChurch = !store.isJustMe && !store.words.isBand
                PLListGroup(
                    header: "My part",
                    footer: inChurch
                        ? "Sets what song screens and stage mode show you. Song leader shows only in church groups."
                        : "Sets what song screens and stage mode show you."
                ) {
                    MyPartTiles(inChurch: inChurch)
                }
                PLListGroup(header: "Appearance", footer: "Stage mode looks the same as the app unless you choose dark or light for it.") {
                    PLSegmentedControl(
                        options: PLAppearance.allCases.map { PLOption(value: $0, label: $0.rawValue) }, selection: $settings.appearance, compact: true
                    )
                    .accessibilityIdentifier("appearance")
                    .padding(.horizontal, PLSpace.s6).padding(.vertical, PLSpace.s5)
                    LightThemePicker(selection: $settings.lightTheme)
                    VStack(alignment: .leading, spacing: PLSpace.s4) {
                        HStack(spacing: PLSpace.s5) {
                            PLIcon(name: "presentation", size: 17, color: .white).frame(width: 30, height: 30)
                                .background(PLColor.palette("night-600"), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            // Whole words: in Dutch at the largest size "Podiummodus" is wider than the room beside the icon (issue #705).
                            PLWholeWords(String(localized: "Stage mode")).plText(.body)
                        }
                        PLSegmentedControl(
                            options: PLStageAppearance.allCases.map { PLOption(value: $0, label: $0.rawValue) }, selection: $settings.stageAppearance,
                            compact: true
                        )
                        .accessibilityIdentifier("stage-appearance")
                    }
                    .padding(.horizontal, PLSpace.s6).padding(.vertical, PLSpace.s5)
                    PLListRow(icon: "type", title: "Smallest text size", subtitle: "Charts never shrink below this") {
                        PLStepper(value: $settings.smallestTextSize, unit: "pt", range: DisplaySettings.minTextSize...DisplaySettings.maxTextSize, size: 32)
                    }
                }
                if store.guideIsHidden {
                    PLListGroup(header: "Help", footer: "Brings the Getting started card back to the top of Practice.") {
                        PLListRow(icon: "info", tile: .sky, title: "Show Getting started", action: { store.showGuide() })
                            .accessibilityIdentifier("show-getting-started")
                    }
                }
                if store.groupGuideOffered {
                    PLListGroup(
                        header: "Help",
                        footer: store.hasSeveralGroups
                            ? String(localized: "Brings the Getting started card back to the top of Home.")
                            : String(localized: "Brings the Getting started card back to the top of \(store.words.homeTitle).")
                    ) {
                        PLListRow(icon: "info", tile: .sky, title: "Show Getting started", action: { store.showGroupGuide() })
                            .accessibilityIdentifier("show-getting-started")
                    }
                }
                PLListGroup(header: "Language", footer: "iOS restarts PraiseLineup in the language you pick.") {
                    PLListRow(
                        icon: "languages", tile: .sky, title: "Language", detail: AppLanguage.currentName, accessory: .chevron,
                        action: {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    )
                    .accessibilityIdentifier("language-row")
                }
                PLListGroup(header: "Library", footer: songbookFooter) {
                    let songbook = store.mark(of: .songbook)
                    PLListRow(icon: songbook.icon, tile: songbook.tile, look: songbook.look, title: "Songbook") {
                        PLSwitch(isOn: Binding(get: { store.showStarterSongs }, set: { on in Task { await account.setStarterSongs(on) } }), label: "Songbook")
                    }
                    .accessibilityIdentifier("starter-songs")
                    // Wherever the Mine tab can show: in one group it shows only while the person has a song of their own (PLS-493).
                    if store.isJustMe || store.hasSeveralGroups || store.hasOwnSongs {
                        let mine = store.mark(of: .mine)
                        PLListRow(
                            icon: mine.icon, tile: mine.tile, look: mine.look, title: plLocalizedString("Your library"), detail: store.libraryName,
                            accessory: .chevron,
                            verbatim: true
                        ) { namingLibrary = true }
                        .accessibilityIdentifier("library-name-row")
                    }
                    NavigationLink(value: PageRoute.settings(.libraryLooks)) {
                        PLListRow(icon: "palette", tile: .sky, title: "Icons and colors", accessory: .chevron)
                    }
                    .buttonStyle(PLRowPressStyle())
                    .accessibilityIdentifier("library-looks-row")
                }
                PLListGroup(header: "Sunday") {
                    NavigationLink(value: PageRoute.settings(.stageFocus)) {
                        PLListRow(icon: "moon-star", tile: .sky, title: "Stage Focus setup", accessory: .chevron)
                    }
                    .buttonStyle(PLRowPressStyle())
                    .accessibilityIdentifier("stage-focus-setup")
                    PLListRow(
                        icon: "calendar", tile: .dawn, title: "Add my services to Calendar",
                        subtitle: calendar.problem
                            ?? (store.isSynced && store.groups.contains { $0.church.kind == .church } ? String(localized: "Church events are added too.") : nil)
                    ) {
                        PLSwitch(
                            isOn: Binding(
                                get: { calendar.isOn },
                                set: { on in
                                    if on { Task { await calendar.turnOn() } } else { calendar.turnOff() }
                                }), label: "Add my services to Calendar")
                    }
                    NavigationLink(value: PageRoute.settings(.notifications)) {
                        PLListRow(icon: "bell", tile: .red, title: "Notifications", detail: push.access == .allowed ? nil : "Off", accessory: .chevron)
                    }
                    .buttonStyle(PLRowPressStyle())
                }
                SpotifySettingsGroup()
                AppleMusicSettingsGroup()
                if store.isSynced { syncGroup }
                if Payments.enabled {
                    PLListGroup(
                        header: "Plus",
                        footer: store.hasPlus
                            ? "Plus is bought once. There is nothing to renew."
                            : String(localized: "One purchase of \(plus.price): unlimited songs of your own, and sync between iPhone and iPad.")
                    ) {
                        if store.hasPlus {
                            PLListRow(
                                icon: "check", tile: .sky, title: "Plus bought",
                                subtitle: plus.needsSignIn
                                    ? "Sign in to sync your songs" : plus.syncProblem.map { String(localized: "Your songs did not sync. \($0)") }
                            )
                            .accessibilityIdentifier("plus-row")
                            PLListRow(
                                title: plus.status == .restoring ? "Restoring…" : "Restore purchase",
                                action: {
                                    Task { await plus.restore(signIn: { await signInRequest.signIn(account, authorization) }) }
                                }
                            )
                            .accessibilityIdentifier("restore-plus-settings")
                        } else {
                            PLListRow(
                                icon: "sparkles", tile: .dawn, title: "PraiseLineup Plus", detail: String(localized: "\(plus.price) once"), accessory: .chevron,
                                action: { showPlus = true }
                            )
                            .accessibilityIdentifier("plus-row")
                            PLListRow(
                                title: plus.status == .restoring ? "Restoring…" : "Restore purchase",
                                action: {
                                    Task {
                                        await plus.restore(signIn: { await signInRequest.signIn(account, authorization) })
                                        if store.hasPlus == false { showPlus = true }
                                    }
                                }
                            )
                            .accessibilityIdentifier("restore-plus-settings")
                        }
                    }
                }
                PLListGroup(header: store.isJustMe ? "Account" : store.words.nounTitle, footer: churchFooter) {
                    if store.account?.church?.role == .churchAdmin {
                        PLListRow(
                            title: store.words.isBand ? String(localized: "Rename the band") : String(localized: "Rename the church"), accessory: .chevron,
                            action: { renaming = true }
                        )
                        .accessibilityIdentifier("rename-group")
                        PLListRow(
                            title: store.words.isBand ? String(localized: "Remove someone from the band") : String(localized: "Remove someone from the church"),
                            accessory: .chevron, action: { removing = true }
                        )
                        .accessibilityIdentifier("remove-member")
                        PLListRow(
                            title: store.words.isBand
                                ? String(localized: "Hand the band to another member") : String(localized: "Hand the church to another member"),
                            accessory: .chevron, action: { handingOver = true }
                        )
                        .accessibilityIdentifier("hand-over")
                    }
                    NavigationLink(value: PageRoute.settings(.contactAndPrivacy)) {
                        PLListRow(title: "Contact and privacy", accessory: .chevron)
                    }
                    .buttonStyle(PLRowPressStyle())
                    .accessibilityIdentifier("contact-and-privacy")
                    if let signedIn = store.account {
                        // A device signed in before Google sign-in existed could only have used Apple.
                        PLListRow(
                            title: "Sign out", subtitle: (signedIn.signedInWith ?? .apple) == .google ? "Signed in with Google" : "Signed in with Apple",
                            action: { signingOut = true }
                        )
                        .accessibilityIdentifier("sign-out")
                        .accountExitQuestion(.signOut, isPresented: $signingOut)
                    }
                    if store.account == nil {
                        PLListRow(title: "Start over", destructive: true, action: { startingOver = true })
                            .accessibilityIdentifier("start-over")
                            .accountExitQuestion(.startOver, isPresented: $startingOver)
                    } else {
                        PLListRow(title: "Delete my account", destructive: true, action: { confirmingDelete = true })
                            .accessibilityIdentifier("delete-account")
                            .accountExitQuestion(.delete(failure: $deleteFailure), isPresented: $confirmingDelete)
                    }
                }
                if let signedIn = store.account {
                    PLListGroup(
                        header: "Sign-ins",
                        footer:
                            "Link both sign-ins and either one opens this account and its library. Linking adds a sign-in to this account; it never merges two accounts.",
                        separatorInset: 58
                    ) {
                        linkRow(.apple, signedIn)
                        if SignInRequest.offersGoogle || signedIn.isLinked(.google) { linkRow(.google, signedIn) }
                    }
                }
                // Only the owner's account sees this; the server checks again on every admin route.
                if appStatus.isOwner {
                    PLListGroup(
                        header: "Owner",
                        footer: "Announcements, the maintenance message, the minimum app version, feature switches, blocked groups and usage counts."
                    ) {
                        NavigationLink(value: PageRoute.settings(.ownerAdmin)) {
                            PLListRow(icon: "lock", tile: .dawn, title: "Owner admin", accessory: .chevron)
                        }
                        .buttonStyle(PLRowPressStyle())
                        .accessibilityIdentifier("owner-admin")
                    }
                }
                // The component gallery is for the accessibility tests: only a run launched with `-plDesignSystem 1` lists it.
                if UserDefaults.standard.bool(forKey: "plDesignSystem") {
                    PLListGroup(header: "Test builds") {
                        NavigationLink(value: PageRoute.settings(.gallery)) {
                            PLListRow(icon: "music-2", tile: .dawn, title: "Design system", subtitle: "Every component, light and dark", accessory: .chevron)
                        }
                        .buttonStyle(PLRowPressStyle())
                    }
                }
            }
            .padding(.vertical, PLSpace.s4).padding(.bottom, PLSpace.s9)
        }
        .plScreenBackground()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
        .plForm(isPresented: $handingOver, draft: store.draftKey(.form("hand over"))) { HandOverSheet(done: $0) }
        .plForm(isPresented: $namingLibrary, draft: DraftKey(.form("library name")), takesTyping: true) { LibraryNameSheet(onClose: $0) }
        .plForm(isPresented: $renaming, draft: store.draftKey(.form("group name")), takesTyping: true) { RenameGroupSheet(done: $0) }
        .plForm(isPresented: $removing, draft: store.draftKey(.form("remove someone"))) { RemoveMemberSheet(done: $0) }
        .plSheet(isPresented: $showPlus, detent: .large) { PlusSheet { showPlus = false } }
        .signInSheet(signInRequest)
        .accountDeleteFailure($deleteFailure)
        .alert(
            "Could not link the sign-in",
            isPresented: Binding(
                get: { linkProblem != nil },
                set: {
                    if !$0 {
                        linkProblem = nil
                        account.failure = nil
                    }
                }), presenting: linkProblem
        ) { _ in
            Button("OK") {}
        } message: { text in
            Text(text)
        }
    }
}

extension SignInProvider {
    /// The company's mark on the provider's row.
    fileprivate var brand: PLSignInBrand {
        switch self {
        case .apple: .apple
        case .google: .google
        }
    }
}

extension SettingsScreen {
    /// One sign-in of the signed-in account: linked, or a row that links it.
    @ViewBuilder fileprivate func linkRow(_ provider: SignInProvider, _ signedIn: AccountSnapshot) -> some View {
        let id = "link-\(provider.rawValue)"
        if signedIn.isLinked(provider) {
            PLListRow(signIn: provider.brand, title: String(localized: "Sign in with \(provider.name)"), detail: "Linked", accessory: .check, wholeWords: true)
                .accessibilityElement(children: .combine).accessibilityIdentifier(id)
        } else {
            PLListRow(
                signIn: provider.brand, title: String(localized: "Link \(provider.name) sign-in"), accessory: .chevron, wholeWords: true,
                action: {
                    Task {
                        switch provider {
                        case .apple: await SignInRequest.linkApple(account, authorization)
                        case .google: await SignInRequest.linkGoogle(account, webAuthentication)
                        }
                        linkProblem = account.failure
                    }
                }
            )
            .disabled(account.busy)
            .accessibilityIdentifier(id)
        }
    }
}

/// Hand the church to another member: they become church admin and this person a leader.
private struct HandOverSheet: View {
    @Environment(Store.self) private var store
    @Environment(AccountModel.self) private var account
    let done: () -> Void
    @Drafted("picked") private var picked: MemberDTO? = nil

    private var others: [MemberDTO] { (store.account?.members ?? []).filter { $0.userID != store.account?.user.id } }

    var body: some View { GroupForm(store) { form($0) } }

    private func form(_ group: FormGroup) -> some View {
        PLSheetContent(title: String(localized: "Hand over \(store.churchName)"), onClose: done) {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                if others.isEmpty {
                    Text(
                        verbatim: store.words.isBand
                            ? String(localized: "Nobody else is in the band yet. Invite someone from Groups, then hand it over.")
                            : String(localized: "Nobody else is in the church yet. Invite someone from Groups, then hand it over.")
                    ).plText(.callout, color: PLColor.textSecondary)
                } else {
                    Text(
                        verbatim: store.words.isBand
                            ? String(localized: "They become the band's leader. You stay a leader.")
                            : String(localized: "They become the church admin. You stay a leader.")
                    ).plText(.callout, color: PLColor.textSecondary)
                    PLListGroup(inset: false) {
                        ForEach(others, id: \.userID) { member in
                            PLListRow(
                                title: member.displayName, subtitle: plRoleText(member.role.detail), accessory: picked == member ? .check : .none,
                                action: { picked = member })
                        }
                    }
                }
                if let failure = account.failure { Text(failure).plText(.subhead, color: PLColor.danger) }
            }
        } footer: {
            PLButton(title: picked.map { String(localized: "Hand over to \($0.displayName)") } ?? String(localized: "Hand over"), size: .lg, full: true) {
                guard let picked else { return }
                Task { if await group.ask(in: store, { await account.handOver(to: picked) }) { done() } }
            }
            .disabled(picked == nil || account.busy)
        }
        .onAppear { account.failure = nil }
    }
}

/// Rename the open group (PLS-47), for its church admin: the name is filled in, and everyone in the group reads the new one.
private struct RenameGroupSheet: View {
    @Environment(Store.self) private var store
    @Environment(AccountModel.self) private var account
    let done: () -> Void
    @Drafted("name") private var name = ""

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View { GroupForm(store) { form($0) } }

    private func form(_ group: FormGroup) -> some View {
        PLSheetContent(title: store.words.isBand ? String(localized: "Rename the band") : String(localized: "Rename the church"), onClose: done) {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                PLTextField(
                    label: store.words.isBand ? String(localized: "Band name") : String(localized: "Church name"), placeholder: store.churchName, text: $name,
                    helper: store.words.isBand
                        ? String(localized: "Everyone in the band sees the new name.") : String(localized: "Everyone in the church sees the new name.")
                )
                .autocorrectionDisabled().submitLabel(.done).accessibilityIdentifier("group-name")
                if let failure = account.failure { Text(failure).plText(.subhead, color: PLColor.danger) }
            }
        } footer: {
            PLButton(title: "Save name", size: .lg, full: true) {
                Task { if await group.ask(in: store, { await account.renameGroup(to: trimmed) }) { done() } }
            }
            .disabled(trimmed.isEmpty || trimmed == store.churchName || account.busy)
            .accessibilityIdentifier("save-group-name")
        }
        .onAppear {
            _name.open(store.churchName)
            account.failure = nil
        }
    }
}

/// Remove someone from the open group (PLS-47), for its church admin: pick a person, then remove them.
private struct RemoveMemberSheet: View {
    @Environment(Store.self) private var store
    @Environment(AccountModel.self) private var account
    let done: () -> Void
    @Drafted("picked") private var picked: MemberDTO? = nil

    private var others: [MemberDTO] { (store.account?.members ?? []).filter { $0.userID != store.account?.user.id } }

    var body: some View { GroupForm(store) { form($0) } }

    private func form(_ group: FormGroup) -> some View {
        PLSheetContent(title: "Remove someone", onClose: done) {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                if others.isEmpty {
                    Text(
                        verbatim: store.words.isBand
                            ? String(localized: "Nobody else is in the band yet.") : String(localized: "Nobody else is in the church yet.")
                    ).plText(.callout, color: PLColor.textSecondary)
                } else {
                    Text("They leave \(store.churchName), and its songs, dates and feed leave their phone. They can join again with a new code.")
                        .plText(.callout, color: PLColor.textSecondary)
                    PLListGroup(inset: false) {
                        ForEach(others, id: \.userID) { member in
                            PLListRow(
                                title: member.displayName, subtitle: plRoleText(member.role.detail(in: store.kind, part: member.part)),
                                accessory: picked == member ? .check : .none, action: { picked = member })
                        }
                    }
                }
                if let failure = account.failure { Text(failure).plText(.subhead, color: PLColor.danger) }
            }
        } footer: {
            PLButton(
                title: picked.map { String(localized: "Remove \($0.displayName)") } ?? String(localized: "Remove"), variant: .destructive, size: .lg, full: true
            ) {
                guard let picked else { return }
                Task { if await group.ask(in: store, { await account.remove(picked) }) { done() } }
            }
            .disabled(picked == nil || account.busy)
            .accessibilityIdentifier("remove-confirm")
        }
        .onAppear { account.failure = nil }
    }
}

/// The language PraiseLineup reads in now, named in that language ("English", "Nederlands"). The choice is iOS's own per-app
/// Language page, which Settings opens; the app has no switch of its own (docs/TECH-SPEC.md section 10a).
enum AppLanguage {
    static var currentName: String {
        let code = Bundle.main.preferredLocalizations.first ?? "en"
        let name = Locale(identifier: code).localizedString(forLanguageCode: code) ?? code
        return name.prefix(1).uppercased() + name.dropFirst()
    }
}
