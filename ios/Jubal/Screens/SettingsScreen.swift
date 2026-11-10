import SwiftUI

enum SettingsRoute: Hashable {
    case root, notifications, gallery, group(GalleryGroup)

    @MainActor @ViewBuilder static func destination(_ route: SettingsRoute) -> some View {
        switch route {
        case .root: SettingsScreen()
        case .notifications: NotificationsScreen()
        case .gallery: GalleryScreen()
        case .group(let g): GalleryGroupScreen(group: g)
        }
    }
}

struct SettingsScreen: View {
    @Environment(DisplaySettings.self) private var settings
    @Environment(ChurchStore.self) private var store
    @Environment(AccountModel.self) private var account
    @Environment(SyncEngine.self) private var sync
    @Environment(CalendarSync.self) private var calendar
    @Environment(PushModel.self) private var push
    @Environment(PlusModel.self) private var plus
    @Environment(\.authorizationController) private var authorization
    @State private var showPlus = false
    /// A row that stands in until its piece arrives (plan PRE-9, backend plan): tapping it says so.
    @State private var comingWithSignIn: String?
    @State private var handingOver = false
    @State private var renaming = false
    @State private var changingLook = false
    @State private var removing = false
    @State private var confirmingDelete = false
    @State private var problem: String?
    @State private var signInRequest = SignInRequest()

    private var churchFooter: String {
        store.account?.church?.role == .churchAdmin
            ? "Handing over makes another member the \(store.words.isBand ? "band's leader" : "church admin") and you a leader. Deleting your account needs a \(store.words.noun) you lead to have another admin first."
            : "Contact and privacy comes in a later update. Deleting your account removes you from the server."
    }

    private var syncGroup: some View {
        let waiting = store.outbox.count
        let title: String = switch sync.status {
        case .syncing: "Syncing"
        case .offline: "Offline"
        case .updateRequired: "Update the app"
        case .failed: "Could not sync"
        case .idle: waiting == 0 ? "Up to date" : "Waiting to send"
        }
        var lines: [String] = []
        if waiting > 0 { lines.append(String(localized: "\(waiting) changes on this device, sent when you are online")) }
        if let at = store.lastSyncedAt { lines.append("Last synced \(at.formatted(date: .omitted, time: .shortened))") }
        if case .failed(let message) = sync.status { lines.append(message) }
        if case .updateRequired(let minimum) = sync.status {
            lines.append(minimum.map { "This version is too old to sync. Update PraiseLineup to \($0) or later." } ?? "This version is too old to sync. Update PraiseLineup.")
        }
        if let refusal = store.lastRefusal { lines.append("The server did not take a change: \(refusal)") }
        return JBListGroup(header: "Sync", footer: "Everything you change is saved on this device first, so the app works with no signal.") {
            JBListRow(icon: "refresh-cw", tile: .sky, title: title, subtitle: lines.isEmpty ? nil : lines.joined(separator: " · "))
                .accessibilityIdentifier("sync-status")
            JBListRow(title: "Sync now", action: { Task { await sync.syncNow() } })
        }
    }

    var body: some View {
        @Bindable var settings = settings
        ScrollView {
            VStack(spacing: 22) {
                JBListGroup {
                    JBListRow(look: store.isJustMe ? nil : store.openLook, title: store.me.name,
                              subtitle: store.isJustMe ? (store.account == nil ? "Just me · Not signed in" : "Just me") : "\(store.churchName) · \(store.me.roleLabel)")
                        .accessibilityIdentifier("settings-profile")
                }
                JBListGroup(header: "My part", footer: "Sets what song screens and stage mode show you. Drums: tempo first, lyrics only. Vocals: lyrics only, bigger text.") {
                    JBSegmentedControl(options: JBPart.allCases.map { JBOption(value: $0, label: $0.rawValue) }, selection: $settings.myPart, compact: true)
                        .padding(.horizontal, JBSpace.s6).padding(.vertical, JBSpace.s5)
                }
                JBListGroup(header: "Appearance", footer: "Stage mode stays dark unless you choose light.") {
                    JBSegmentedControl(options: JBAppearance.allCases.map { JBOption(value: $0, label: $0.rawValue) }, selection: $settings.appearance, compact: true)
                        .padding(.horizontal, JBSpace.s6).padding(.vertical, JBSpace.s5)
                    VStack(alignment: .leading, spacing: JBSpace.s4) {
                        HStack(spacing: JBSpace.s5) {
                            JBIcon(name: "presentation", size: 17, color: .white).frame(width: 30, height: 30)
                                .background(JBColor.palette("night-600"), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            Text("Stage mode").peText(.body)
                        }
                        JBSegmentedControl(options: JBStageAppearance.allCases.map { JBOption(value: $0, label: $0.rawValue) }, selection: $settings.stageAppearance, compact: true)
                    }
                    .padding(.horizontal, JBSpace.s6).padding(.vertical, JBSpace.s5)
                    JBListRow(icon: "type", title: "Smallest text size", subtitle: "Charts never shrink below this") {
                        JBStepper(value: $settings.smallestTextSize, unit: "pt", range: DisplaySettings.minTextSize...DisplaySettings.maxTextSize, size: 32)
                    }
                }
                JBListGroup(header: "Library", footer: "Ten songs that come with the app. They stay hidden until you turn this on, and they follow your sign-in. A Sunday or setlist that already uses one still plays it.") {
                    JBListRow(icon: "music-2", tile: .dawn, title: "Starter songs") {
                        JBSwitch(isOn: Binding(get: { store.showStarterSongs }, set: { on in Task { await account.setStarterSongs(on) } }), label: "Starter songs")
                    }
                    .accessibilityIdentifier("starter-songs")
                }
                JBListGroup(header: "Sunday", footer: "Stage Focus comes in a later update.") {
                    JBListRow(icon: "moon-star", tile: .sky, title: "Stage Focus setup", accessory: .chevron, action: { comingWithSignIn = "Stage Focus" })
                    JBListRow(icon: "calendar", tile: .dawn, title: "Add my services to Calendar", subtitle: calendar.problem) {
                        JBSwitch(isOn: Binding(get: { calendar.isOn }, set: { on in
                            if on { Task { await calendar.turnOn() } } else { calendar.turnOff() }
                        }), label: "Add my services to Calendar")
                    }
                    NavigationLink(value: SettingsRoute.notifications) {
                        JBListRow(icon: "bell", tile: .red, title: "Notifications", detail: push.access == .allowed ? nil : "Off", accessory: .chevron)
                    }
                    .buttonStyle(JBRowPressStyle())
                }
                SpotifySettingsGroup()
                AppleMusicSettingsGroup()
                if store.isSynced { syncGroup }
                JBListGroup(header: "Plus", footer: store.hasPlus ? "Plus is bought once. There is nothing to renew." : "One purchase of \(plus.price): unlimited songs of your own, and sync between iPhone and iPad.") {
                    if store.hasPlus {
                        JBListRow(icon: "check", tile: .sky, title: "Plus bought",
                                  subtitle: plus.needsSignIn ? "Sign in to sync your songs" : plus.syncProblem.map { "Your songs did not sync. \($0)" })
                            .accessibilityIdentifier("plus-row")
                        JBListRow(title: plus.status == .restoring ? "Restoring…" : "Restore purchase", action: {
                            Task { await plus.restore(signIn: { await signInRequest.signIn(account, authorization) }) }
                        })
                        .accessibilityIdentifier("restore-plus-settings")
                    } else {
                        JBListRow(icon: "sparkles", tile: .dawn, title: "PraiseLineup Plus", detail: "\(plus.price) once", accessory: .chevron, action: { showPlus = true })
                            .accessibilityIdentifier("plus-row")
                        JBListRow(title: plus.status == .restoring ? "Restoring…" : "Restore purchase", action: {
                            Task { await plus.restore(signIn: { await signInRequest.signIn(account, authorization) }); if store.hasPlus == false { showPlus = true } }
                        })
                        .accessibilityIdentifier("restore-plus-settings")
                    }
                }
                JBListGroup(header: store.isJustMe ? "Account" : store.words.nounTitle, footer: churchFooter) {
                    if let id = store.account?.church?.id {
                        JBListRow(look: store.look(of: id), title: "Icon and color", subtitle: "How \(store.churchName) looks to you", accessory: .chevron, action: { changingLook = true })
                            .accessibilityIdentifier("group-look")
                    }
                    if store.account?.church?.role == .churchAdmin {
                        JBListRow(title: "Rename the \(store.words.noun)", accessory: .chevron, action: { renaming = true })
                            .accessibilityIdentifier("rename-group")
                        JBListRow(title: "Remove someone from the \(store.words.noun)", accessory: .chevron, action: { removing = true })
                            .accessibilityIdentifier("remove-member")
                        JBListRow(title: "Hand the \(store.words.noun) to another member", accessory: .chevron, action: { handingOver = true })
                            .accessibilityIdentifier("hand-over")
                    }
                    JBListRow(title: "Contact and privacy", accessory: .chevron, action: { comingWithSignIn = "Contact and privacy" })
                    if let signedIn = store.account {
                        // A device signed in before Google sign-in existed could only have used Apple.
                        JBListRow(title: "Sign out", subtitle: (signedIn.signedInWith ?? .apple) == .google ? "Signed in with Google" : "Signed in with Apple",
                                  action: { account.signOut() })
                            .accessibilityIdentifier("sign-out")
                    }
                    JBListRow(title: "Delete my account", destructive: true, action: { if store.account == nil { comingWithSignIn = "Deleting your account" } else { confirmingDelete = true } })
                        .accessibilityIdentifier("delete-account")
                }
                // The component gallery is for the accessibility tests: only a run launched with `-peDesignSystem 1` lists it.
                if UserDefaults.standard.bool(forKey: "peDesignSystem") {
                    JBListGroup(header: "Test builds") {
                        NavigationLink(value: SettingsRoute.gallery) {
                            JBListRow(icon: "music-2", tile: .dawn, title: "Design system", subtitle: "Every component, light and dark", accessory: .chevron)
                        }
                        .buttonStyle(JBRowPressStyle())
                    }
                }
            }
            .padding(.vertical, JBSpace.s4).padding(.bottom, JBSpace.s9)
        }
        .peScreenBackground()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
        .peSheet(isPresented: $handingOver) { HandOverSheet { handingOver = false } }
        .peSheet(isPresented: $changingLook, detent: .large) {
            if let id = store.account?.church?.id { GroupLookSheet(groupID: id) { changingLook = false } }
        }
        .peSheet(isPresented: $renaming, takesTyping: true) { RenameGroupSheet { renaming = false } }
        .peSheet(isPresented: $removing) { RemoveMemberSheet { removing = false } }
        .peSheet(isPresented: $showPlus, detent: .large) { PlusSheet { showPlus = false } }
        .signInSheet(signInRequest)
        .confirmationDialog("Delete your account?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete my account", role: .destructive) {
                Task { if !(await account.deleteAccount()) { problem = account.failure } }
            }
        } message: {
            // The server keeps no Google token, so there is no link to end there: the person removes the app from their Google account themselves.
            if store.account?.signedInWith == .google {
                Text("This removes you, your posts and your notes from the server, and clears this device. \(store.words.nounTitle) songs and setlists stay with the \(store.words.noun). Your Google account lists PraiseLineup until you remove it there.")
            } else {
                Text("This removes you, your posts and your notes from the server, ends your Sign in with Apple link to this app, and clears this device. \(store.words.nounTitle) songs and setlists stay with the \(store.words.noun).")
            }
        }
        .alert("Could not delete your account", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK") {}
        } message: { Text(problem ?? "") }
        .alert("Comes later", isPresented: Binding(get: { comingWithSignIn != nil }, set: { if !$0 { comingWithSignIn = nil } }), presenting: comingWithSignIn) { _ in
            Button("OK") {}
        } message: { item in
            Text("\(item) comes in a later update.")
        }
    }
}

/// Hand the church to another member: they become church admin and this person a leader.
private struct HandOverSheet: View {
    @Environment(ChurchStore.self) private var store
    @Environment(AccountModel.self) private var account
    let done: () -> Void
    @State private var picked: MemberDTO?

    private var others: [MemberDTO] { (store.account?.members ?? []).filter { $0.userID != store.account?.user.id } }

    var body: some View {
        VStack(alignment: .leading, spacing: JBSpace.s6) {
            Text("Hand over \(store.churchName)").peText(.title2).accessibilityAddTraits(.isHeader)
            if others.isEmpty {
                Text("Nobody else is in the \(store.words.noun) yet. Invite someone from \(store.words.groupTab), then hand it over.").peText(.callout, color: JBColor.textSecondary)
            } else {
                Text("They become the \(store.words.isBand ? "band's leader" : "church admin"). You stay a leader.").peText(.callout, color: JBColor.textSecondary)
                JBListGroup(inset: false) {
                    ForEach(others, id: \.userID) { member in
                        JBListRow(title: member.displayName, subtitle: member.role.detail, accessory: picked == member ? .check : .none, action: { picked = member })
                    }
                }
            }
            if let failure = account.failure { Text(failure).peText(.subhead, color: JBColor.danger) }
            JBButton(title: picked.map { "Hand over to \($0.displayName)" } ?? "Hand over", size: .lg, full: true) {
                guard let picked else { return }
                Task { if await account.handOver(to: picked) { done() } }
            }
            .disabled(picked == nil || account.busy)
            Spacer(minLength: 0)
        }
        .padding(JBSpace.s7)
        .onAppear { account.failure = nil }
    }
}

/// Rename the open group (PLS-47), for its church admin: the name is filled in, and everyone in the group reads the new one.
private struct RenameGroupSheet: View {
    @Environment(ChurchStore.self) private var store
    @Environment(AccountModel.self) private var account
    let done: () -> Void
    @State private var name = ""

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        JBSheetContent(title: "Rename the \(store.words.noun)", onClose: done) {
            VStack(alignment: .leading, spacing: JBSpace.s5) {
                JBTextField(label: "\(store.words.nounTitle) name", placeholder: store.churchName, text: $name,
                            helper: "Everyone in the \(store.words.noun) sees the new name.")
                    .autocorrectionDisabled().submitLabel(.done).accessibilityIdentifier("group-name")
                if let failure = account.failure { Text(failure).peText(.subhead, color: JBColor.danger) }
            }
        } footer: {
            JBButton(title: "Save name", size: .lg, full: true) {
                Task { if await account.renameGroup(to: trimmed) { done() } }
            }
            .disabled(trimmed.isEmpty || trimmed == store.churchName || account.busy)
            .accessibilityIdentifier("save-group-name")
        }
        .onAppear { name = store.churchName; account.failure = nil }
    }
}

/// Remove someone from the open group (PLS-47), for its church admin: pick a person, then remove them.
private struct RemoveMemberSheet: View {
    @Environment(ChurchStore.self) private var store
    @Environment(AccountModel.self) private var account
    let done: () -> Void
    @State private var picked: MemberDTO?

    private var others: [MemberDTO] { (store.account?.members ?? []).filter { $0.userID != store.account?.user.id } }

    var body: some View {
        JBSheetContent(title: "Remove someone", onClose: done) {
            VStack(alignment: .leading, spacing: JBSpace.s5) {
                if others.isEmpty {
                    Text("Nobody else is in the \(store.words.noun) yet.").peText(.callout, color: JBColor.textSecondary)
                } else {
                    Text("They leave \(store.churchName), and its songs, dates and feed leave their phone. They can join again with a new code.")
                        .peText(.callout, color: JBColor.textSecondary)
                    JBListGroup(inset: false) {
                        ForEach(others, id: \.userID) { member in
                            JBListRow(title: member.displayName, subtitle: member.role.detail(in: store.kind, part: member.part),
                                      accessory: picked == member ? .check : .none, action: { picked = member })
                        }
                    }
                }
                if let failure = account.failure { Text(failure).peText(.subhead, color: JBColor.danger) }
            }
        } footer: {
            JBButton(title: picked.map { "Remove \($0.displayName)" } ?? "Remove", variant: .destructive, size: .lg, full: true) {
                guard let picked else { return }
                Task { if await account.remove(picked) { done() } }
            }
            .disabled(picked == nil || account.busy)
            .accessibilityIdentifier("remove-confirm")
        }
        .onAppear { account.failure = nil }
    }
}
