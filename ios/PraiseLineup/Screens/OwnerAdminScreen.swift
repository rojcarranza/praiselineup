import Domain
import SwiftUI

/// Screen 23, for the owner's account only: counts, announcements, the maintenance message and minimum version, feature switches, the
/// licensed catalog and blocked groups.
struct OwnerAdminScreen: View {
    @Environment(AccountModel.self) private var account
    @Environment(Store.self) private var store
    @Environment(AppStatusModel.self) private var status
    @State private var admin: OwnerAdminModel?
    @State private var posting = false
    @State private var editingConfig = false
    @State private var editingSwitch: AdminSwitchDTO?
    @State private var addingSwitch = false
    @State private var blocking = false
    @State private var addingCatalogSong = false
    @State private var openCatalogSong: AdminCatalogSongDTO?

    var body: some View {
        ScrollView {
            if let admin {
                content(admin)
            }
        }
        .plScreenBackground()
        .navigationTitle("Owner admin")
        .navigationBarTitleDisplayMode(.large)
        .task {
            let model = admin ?? OwnerAdminModel(api: account.api)
            admin = model
            await model.load()
        }
        .plRefreshable { await admin?.load() }
    }

    private func content(_ admin: OwnerAdminModel) -> some View {
        VStack(spacing: 22) {
            if let failure = admin.failure {
                PLBanner(tone: .danger, title: "Could not reach the server", message: failure)
                    .padding(.horizontal, PLSpace.s6).accessibilityIdentifier("admin-failure")
            }
            statsGroup(admin)
            announcementsGroup(admin)
            configGroup(admin)
            switchesGroup(admin)
            if let catalog = admin.catalog { catalogGroup(catalog) }
            PLListGroup(
                header: "Blocked groups", footer: "A blocked group is refused on every route. The server tells you how many are blocked, never what is in them."
            ) {
                PLListRow(icon: "lock", tile: .red, title: "Block or unblock a group", accessory: .chevron, action: { blocking = true })
                    .accessibilityIdentifier("admin-block")
            }
        }
        .padding(.vertical, PLSpace.s4).padding(.bottom, PLSpace.s9)
        .plForm(isPresented: $posting, draft: DraftKey(.form("announcement")), takesTyping: true) { AnnouncementSheet(admin: admin, done: $0) }
        .plForm(isPresented: $editingConfig, draft: DraftKey(.form("app config")), takesTyping: true) { ConfigSheet(admin: admin, done: $0) }
        .plForm(isPresented: $addingSwitch, draft: DraftKey(.form("new switch")), takesTyping: true) { NewSwitchSheet(admin: admin, done: $0) }
        .plForm(item: $editingSwitch, draft: { DraftKey(.form("switch \($0.key)")) }, detent: .large, takesTyping: true) {
            SwitchSheet(admin: admin, key: $0.key, done: $1)
        }
        .plForm(isPresented: $blocking, draft: DraftKey(.form("block")), detent: .large, takesTyping: true) { BlockSheet(admin: admin, done: $0) }
        .plForm(isPresented: $addingCatalogSong, draft: DraftKey(.form("catalog song")), detent: .large, takesTyping: true) {
            NewCatalogSongSheet(admin: admin, done: $0)
        }
        .plSheet(item: $openCatalogSong) { item in CatalogSongSheet(admin: admin, id: item.id) { openCatalogSong = nil } }
    }

    private func statsGroup(_ admin: OwnerAdminModel) -> some View {
        PLListGroup(header: "Usage", footer: "Counts only, read from the server. Practice sessions are not counted, because the app does not send them.") {
            if let s = admin.stats {
                PLListRow(title: "Groups", detail: "\(s.churches)").accessibilityIdentifier("admin-stat-groups")
                PLListRow(title: "Active this week", detail: "\(s.activeChurchesThisWeek)").accessibilityIdentifier("admin-stat-active")
                PLListRow(title: "People", detail: "\(s.users)").accessibilityIdentifier("admin-stat-people")
                PLListRow(title: "Published dates", detail: "\(s.publishedLineups)").accessibilityIdentifier("admin-stat-published")
                PLListRow(title: "Blocked groups", detail: "\(s.blockedChurches)").accessibilityIdentifier("admin-stat-blocked")
            } else if admin.statsState == .failed {
                PLListRow(title: "Could not read counts", subtitle: "Pull down to try again.").accessibilityIdentifier("admin-stats-failed")
            } else {
                PLListRow(title: "Reading counts…")
            }
        }
    }

    private func announcementsGroup(_ admin: OwnerAdminModel) -> some View {
        PLListGroup(header: "Announcements", footer: "Everyone signed in sees a running announcement as a banner until they close it.") {
            ForEach(admin.announcements) { item in
                PLListRow(title: item.title, subtitle: "\(item.body)\n\(Self.window(item))") {
                    Button("Remove") { Task { await admin.remove(item) } }
                        .plText(.callout, color: PLColor.danger).disabled(admin.busy)
                }
                .accessibilityIdentifier("admin-announcement")
            }
            PLListRow(icon: "megaphone", tile: .dawn, title: "New announcement", accessory: .chevron, action: { posting = true })
                .accessibilityIdentifier("admin-new-announcement")
        }
    }

    private static func window(_ item: AnnouncementDTO) -> String {
        let from = item.startsAt.formatted(date: .abbreviated, time: .shortened)
        guard let end = item.endsAt else { return "From \(from), until removed" }
        return "\(from) to \(end.formatted(date: .abbreviated, time: .shortened))"
    }

    private func configGroup(_ admin: OwnerAdminModel) -> some View {
        let read = admin.configState == .read
        let unread = admin.configState == .failed ? String(localized: "Could not read") : String(localized: "Reading…")
        return PLListGroup(
            header: "Maintenance and version",
            footer: "An app older than the minimum version is told to update. The maintenance message shows as a banner for everyone."
        ) {
            PLListRow(
                icon: "settings", tile: .sky, title: "Maintenance message", subtitle: read ? (admin.config.maintenanceMessage ?? "None") : unread,
                accessory: .chevron, action: { editingConfig = true }
            )
            .accessibilityIdentifier("admin-maintenance")
            PLListRow(
                icon: "refresh-cw", tile: .sky, title: "Minimum app version", subtitle: read ? (admin.config.minAppVersion ?? "None set") : unread,
                accessory: .chevron, action: { editingConfig = true }
            )
            .accessibilityIdentifier("admin-min-version")
            if read, let applied = Self.appliedMinimum(set: admin.config.minAppVersion, applied: admin.serverMinimum) {
                PLListRow(title: "Applied now", subtitle: "\(applied), the version the server tells apps to need").accessibilityIdentifier(
                    "admin-applied-version")
            }
        }
    }

    /// The server also holds a minimum of its own and applies the stricter one; the owner's page names it when it is not the one just set.
    static func appliedMinimum(set: String?, applied: String?) -> String? {
        guard let applied, !applied.isEmpty, applied != set else { return nil }
        return applied
    }

    private func switchesGroup(_ admin: OwnerAdminModel) -> some View {
        PLListGroup(header: "Feature switches", footer: "A switch is on or off for everyone. Open one to set it for a single group first.") {
            ForEach(admin.switches) { item in
                PLListRow(title: item.key, subtitle: Self.summary(item), accessory: .chevron, action: { editingSwitch = item })
                    .accessibilityIdentifier("admin-switch-\(item.key)")
            }
            PLListRow(icon: "check", tile: .dawn, title: "New switch", accessory: .chevron, action: { addingSwitch = true })
                .accessibilityIdentifier("admin-new-switch")
        }
    }

    /// Songs the owner licensed for every church (PLS-310). Churches see them only while the catalog's switch is on for them.
    private func catalogGroup(_ catalog: [AdminCatalogSongDTO]) -> some View {
        PLListGroup(
            header: "Licensed catalog",
            footer:
                "Songs you licensed for every church. A church sees them in Library while the \(SongLicence.switchKey) switch is on for it. A song leaves Library when its licence ends; a setlist that holds it keeps it."
        ) {
            ForEach(catalog) { song in
                PLListRow(title: song.title, subtitle: Self.licence(song), accessory: .chevron, action: { openCatalogSong = song })
                    .accessibilityIdentifier("admin-catalog-\(song.id.uuidString)")
            }
            PLListRow(icon: "plus", tile: .dawn, title: "Add a licensed song", accessory: .chevron, action: { addingCatalogSong = true })
                .accessibilityIdentifier("admin-catalog-add")
        }
    }

    /// Who a catalog song is licensed from and how long: "PraiseCharts · until 1 Jan 2027", or that its licence ended.
    static func licence(_ song: AdminCatalogSongDTO, now: Date = Date()) -> String {
        let from = song.licensor ?? ""
        if let start = song.licensedFrom, start > now { return String(localized: "\(from) · from \(start.formatted(date: .abbreviated, time: .omitted))") }
        guard let until = song.licensedUntil else { return String(localized: "\(from) · no end date") }
        let day = until.formatted(date: .abbreviated, time: .omitted)
        return until > now ? String(localized: "\(from) · until \(day)") : String(localized: "\(from) · ended \(day)")
    }

    private static func summary(_ item: AdminSwitchDTO) -> String {
        var parts = [item.enabled ? "On for everyone" : "Off for everyone"]
        if let v = item.minAppVersion { parts.append("from \(v)") }
        if !item.churches.isEmpty { parts.append("\(item.churches.count) group setting\(item.churches.count == 1 ? "" : "s")") }
        return parts.joined(separator: " · ")
    }
}

/// A short form that shows the server's reason when it refuses.
private struct AdminFailure: View {
    let admin: OwnerAdminModel
    var body: some View {
        if let failure = admin.failure { Text(failure).plText(.subhead, color: PLColor.danger).accessibilityIdentifier("admin-sheet-failure") }
    }
}

private struct AnnouncementSheet: View {
    let admin: OwnerAdminModel
    let done: () -> Void
    @Drafted("title") private var title = ""
    @Drafted("text") private var text = ""
    @Drafted("days") private var days: Int? = 7

    private var ready: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        PLSheetContent(title: "New announcement", onClose: done) {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                PLTextField(label: "Title", placeholder: "Update 1.2 is out", text: $title, helper: "Up to 80 characters").accessibilityIdentifier(
                    "admin-announcement-title")
                PLTextField(label: "Text", placeholder: "What everyone should know", text: $text, helper: "Up to 500 characters", multiline: true, rows: 3)
                    .accessibilityIdentifier("admin-announcement-text")
                Text("Shows for").plText(.footnote, color: PLColor.textSecondary)
                PLSegmentedControl(
                    options: [
                        PLOption(value: 1, label: "1 day"), PLOption(value: 7, label: "1 week"), PLOption(value: 30, label: "30 days"),
                        PLOption(value: 0, label: "Until removed"),
                    ],
                    selection: Binding(get: { days ?? 0 }, set: { days = $0 == 0 ? nil : $0 }), compact: true)
                AdminFailure(admin: admin)
            }
        } footer: {
            PLButton(title: "Post announcement", size: .lg, full: true) {
                Task {
                    if await admin.post(
                        title: title.trimmingCharacters(in: .whitespacesAndNewlines), text: text.trimmingCharacters(in: .whitespacesAndNewlines), days: days)
                    {
                        done()
                    }
                }
            }
            .disabled(!ready || admin.busy).accessibilityIdentifier("admin-post")
        }
        .onAppear { admin.failure = nil }
    }
}

private struct ConfigSheet: View {
    let admin: OwnerAdminModel
    let done: () -> Void
    @Drafted("message") private var message = ""
    @Drafted("version") private var version = ""

    /// Puts the server's values in the fields, except a field the owner has typed in: a read that succeeds after "Read again" keeps what was typed.
    private func fill() {
        _message.open(admin.config.maintenanceMessage ?? "")
        _version.open(admin.config.minAppVersion ?? "")
    }

    var body: some View {
        PLSheetContent(title: "Maintenance and version", onClose: done) {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                if admin.configState != .read {
                    // Saving would send two empty fields and clear what the server holds, so Save waits for a read.
                    Text("The current message and version could not be read yet, so nothing can be saved. Read them again first.")
                        .plText(.subhead, color: PLColor.textSecondary).accessibilityIdentifier("admin-config-unread")
                    PLButton(title: "Read again", variant: .secondary, full: true) { Task { await admin.load() } }
                        .disabled(admin.busy).accessibilityIdentifier("admin-config-reread")
                }
                PLTextField(
                    label: "Maintenance message", placeholder: "Back at 10:00", text: $message, helper: "Up to 300 characters. Empty clears it.",
                    multiline: true, rows: 3
                )
                .accessibilityIdentifier("admin-maintenance-text")
                PLTextField(label: "Minimum app version", placeholder: "1.4 or 1.4.2", text: $version, helper: "Empty clears it.", mono: true)
                    .autocorrectionDisabled().textInputAutocapitalization(.never).accessibilityIdentifier("admin-version-text")
                AdminFailure(admin: admin)
            }
        } footer: {
            PLButton(title: "Save", size: .lg, full: true) {
                Task { if await admin.saveConfig(minAppVersion: version, maintenanceMessage: message) { done() } }
            }
            .disabled(admin.busy || admin.configState != .read).accessibilityIdentifier("admin-save-config")
        }
        .onAppear {
            fill()
            admin.failure = nil
        }
        .onChange(of: admin.configState) { _, state in if state == .read { fill() } }
    }
}

private struct NewSwitchSheet: View {
    let admin: OwnerAdminModel
    let done: () -> Void
    @Drafted("key") private var key = ""

    var body: some View {
        PLSheetContent(title: "New switch", onClose: done) {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                PLTextField(
                    label: "Key", placeholder: "backing-band", text: $key, helper: "Lowercase letters, digits and _ . - only. It starts off.", mono: true
                )
                .autocorrectionDisabled().textInputAutocapitalization(.never).accessibilityIdentifier("admin-switch-key")
                AdminFailure(admin: admin)
            }
        } footer: {
            PLButton(title: "Add switch", size: .lg, full: true) {
                Task { if await admin.setSwitch(key, enabled: false, minAppVersion: nil) { done() } }
            }
            .disabled(!OwnerAdminModel.isValidSwitchKey(key) || admin.busy).accessibilityIdentifier("admin-add-switch")
        }
        .onAppear { admin.failure = nil }
    }
}

/// One switch: its global setting and minimum version, and the groups the owner set apart from it.
private struct SwitchSheet: View {
    let admin: OwnerAdminModel
    let key: String
    let done: () -> Void
    @Environment(Store.self) private var store
    @Drafted("version") private var version = ""
    @Drafted("groupID") private var groupID = ""

    private var item: AdminSwitchDTO? { admin.switches.first { $0.key == key } }
    private var typedGroup: UUID? { UUID(uuidString: groupID.trimmingCharacters(in: .whitespacesAndNewlines)) }

    private func name(of id: UUID) -> String { store.groups.first { $0.id == id }?.church.name ?? id.uuidString }

    var body: some View {
        PLSheetContent(title: key, onClose: done) {
            if let item {
                ScrollView {
                    VStack(alignment: .leading, spacing: PLSpace.s5) {
                        PLListGroup(inset: false) {
                            PLListRow(title: "On for everyone") {
                                PLSwitch(
                                    isOn: Binding(
                                        get: { item.enabled },
                                        set: { on in Task { await admin.setSwitch(key, enabled: on, minAppVersion: item.minAppVersion) } }),
                                    label: "On for everyone")
                            }
                            .accessibilityIdentifier("admin-switch-global")
                        }
                        PLTextField(
                            label: "Only apps from version", placeholder: "No minimum", text: $version,
                            helper: "Older apps do not offer the feature. Empty clears it.", mono: true
                        )
                        .autocorrectionDisabled().textInputAutocapitalization(.never).accessibilityIdentifier("admin-switch-version")
                        PLButton(title: "Save version", variant: .secondary, full: true) {
                            let trimmed = version.trimmingCharacters(in: .whitespaces)
                            Task { await admin.setSwitch(key, enabled: item.enabled, minAppVersion: trimmed.isEmpty ? nil : trimmed) }
                        }
                        .disabled(admin.busy || version.trimmingCharacters(in: .whitespaces) == (item.minAppVersion ?? ""))
                        Text("Groups set apart").plText(.headline)
                        ForEach(item.churches, id: \.churchID) { own in
                            PLListRow(title: name(of: own.churchID), subtitle: own.enabled ? "On" : "Off") {
                                Button("Clear") { Task { await admin.clearSwitch(key, in: own.churchID) } }.plText(.callout, color: PLColor.danger).disabled(
                                    admin.busy)
                            }
                        }
                        groupPicker(item)
                        AdminFailure(admin: admin)
                        PLButton(title: "Delete switch", variant: .destructive, full: true) {
                            Task { if await admin.deleteSwitch(key) { done() } }
                        }
                        .disabled(admin.busy).accessibilityIdentifier("admin-delete-switch")
                    }
                }
            }
        }
        .onAppear {
            _version.open(item?.minAppVersion ?? "")
            admin.failure = nil
        }
    }

    @ViewBuilder private func groupPicker(_ item: AdminSwitchDTO) -> some View {
        Text("Set it for one group").plText(.subhead, color: PLColor.textSecondary)
        ForEach(store.groups) { group in
            let own = item.churches.first { $0.churchID == group.id }
            PLListRow(title: group.church.name, subtitle: own.map { $0.enabled ? "On for this group" : "Off for this group" } ?? "Follows the global switch") {
                Button(own?.enabled == true ? "Turn off" : "Turn on") { Task { await admin.setSwitch(key, in: group.id, enabled: own?.enabled != true) } }
                    .plText(.callout, color: PLColor.accent).disabled(admin.busy)
            }
        }
        PLTextField(label: "Another group's id", placeholder: "Paste a group id", text: $groupID, mono: true)
            .autocorrectionDisabled().textInputAutocapitalization(.never)
        HStack {
            // The pasted id stays after a refusal, as the block sheet's does, so the owner does not paste it again.
            PLButton(title: "Turn on", variant: .secondary) {
                if let id = typedGroup { Task { if await admin.setSwitch(key, in: id, enabled: true) { groupID = "" } } }
            }
            PLButton(title: "Turn off", variant: .secondary) {
                if let id = typedGroup { Task { if await admin.setSwitch(key, in: id, enabled: false) { groupID = "" } } }
            }
        }
        .disabled(typedGroup == nil || admin.busy)
    }
}

/// Blocks or unblocks a group by its id. The owner's own groups are listed; any other group is entered by id.
private struct BlockSheet: View {
    let admin: OwnerAdminModel
    let done: () -> Void
    @Environment(Store.self) private var store
    @Drafted("groupID") private var groupID = ""

    private var typedGroup: UUID? { UUID(uuidString: groupID.trimmingCharacters(in: .whitespacesAndNewlines)) }

    var body: some View {
        PLSheetContent(title: "Block a group", onClose: done) {
            ScrollView {
                VStack(alignment: .leading, spacing: PLSpace.s5) {
                    Text("A blocked group's people are refused on every route under it. Unblocking brings it back.").plText(
                        .callout, color: PLColor.textSecondary)
                    if !store.groups.isEmpty {
                        Text("Your groups").plText(.headline)
                        ForEach(store.groups) { group in
                            PLListRow(title: group.church.name, subtitle: group.summary) {
                                HStack(spacing: PLSpace.s4) {
                                    Button("Block") { Task { await admin.setBlocked(group.id, blocked: true) } }.plText(.callout, color: PLColor.danger)
                                        .disabled(admin.busy)
                                    Button("Unblock") { Task { await admin.setBlocked(group.id, blocked: false) } }.plText(.callout, color: PLColor.accent)
                                        .disabled(admin.busy)
                                }
                            }
                        }
                    }
                    PLTextField(label: "Another group's id", placeholder: "Paste a group id", text: $groupID, mono: true)
                        .autocorrectionDisabled().textInputAutocapitalization(.never).accessibilityIdentifier("admin-block-id")
                    HStack {
                        PLButton(title: "Block", variant: .destructive) {
                            if let id = typedGroup { Task { if await admin.setBlocked(id, blocked: true) { groupID = "" } } }
                        }
                        .accessibilityIdentifier("admin-block-go")
                        PLButton(title: "Unblock", variant: .secondary) {
                            if let id = typedGroup { Task { if await admin.setBlocked(id, blocked: false) { groupID = "" } } }
                        }
                    }
                    .disabled(typedGroup == nil || admin.busy)
                    if let stats = admin.stats { Text("\(stats.blockedChurches) blocked now").plText(.subhead, color: PLColor.textSecondary) }
                    AdminFailure(admin: admin)
                }
            }
        }
        .onAppear { admin.failure = nil }
    }
}

/// Adds a licensed song: its chart pasted as ChordPro, who licensed it, the owner's own reference and when the licence ends.
private struct NewCatalogSongSheet: View {
    let admin: OwnerAdminModel
    let done: () -> Void
    @Drafted("chart") private var chart = ""
    @Drafted("licensor") private var licensor = ""
    @Drafted("reference") private var reference = ""
    @Drafted("ends") private var ends = false
    @Drafted("until") private var until = Calendar.current.date(byAdding: .year, value: 1, to: .now) ?? .now

    private var draft: CatalogSongBody? { CatalogSongBody(chart: chart, licensor: licensor, licenceReference: reference, until: ends ? until : nil) }

    /// What the pasted chart reads as, or what it still needs.
    private var reading: String {
        guard !chart.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return String(localized: "Paste the chart with its {title}, {artist}, {key} and {copyright} lines.")
        }
        guard let song = draft else { return String(localized: "The chart needs a {title} line and chords.") }
        let reads = [song.title, song.artist, String(localized: "key \(song.key)")].filter { !$0.isEmpty }.joined(separator: " · ")
        let missing = song.missing
        return missing.isEmpty
            ? String(localized: "Reads as \(reads).") : String(localized: "Reads as \(reads). Still needs \(missing.joined(separator: " and ")).")
    }

    var body: some View {
        PLSheetContent(title: "Add a licensed song", onClose: done) {
            ScrollView {
                VStack(alignment: .leading, spacing: PLSpace.s5) {
                    PLTextField(
                        label: "Chart", placeholder: "{title: Song title}", text: $chart, helper: "ChordPro, as the song editor reads it.", mono: true,
                        multiline: true, rows: 8
                    )
                    .autocorrectionDisabled().textInputAutocapitalization(.never).accessibilityIdentifier("admin-catalog-chart")
                    Text(reading).plText(.footnote, color: PLColor.textSecondary).accessibilityIdentifier("admin-catalog-reading")
                    PLTextField(label: "Licensed from", placeholder: "PraiseCharts", text: $licensor, helper: "Churches see it under the chart.")
                        .accessibilityIdentifier("admin-catalog-licensor")
                    PLTextField(label: "Your reference", placeholder: "Agreement or invoice number", text: $reference, helper: "Only you see it.")
                        .accessibilityIdentifier("admin-catalog-reference")
                    VStack(alignment: .leading, spacing: PLSpace.s3) {
                        Toggle("The licence ends", isOn: $ends).tint(PLColor.accent).accessibilityIdentifier("admin-catalog-ends")
                        if ends { DatePicker("Ends", selection: $until, in: Date.now..., displayedComponents: .date).tint(PLColor.accent) }
                    }
                    .font(PLFont.sans(500, 16, relativeTo: .body))
                    AdminFailure(admin: admin)
                }
            }
        } footer: {
            PLButton(title: "Add to catalog", size: .lg, full: true) {
                guard let song = draft else { return }
                Task { if await admin.addCatalogSong(song) { done() } }
            }
            .disabled(draft.map { !$0.missing.isEmpty } ?? true || admin.busy).accessibilityIdentifier("admin-catalog-save")
        }
        .onAppear { admin.failure = nil }
    }
}

/// One catalog song: its licence, and the two ways it leaves the catalog.
private struct CatalogSongSheet: View {
    let admin: OwnerAdminModel
    let id: UUID
    let done: () -> Void

    private var song: AdminCatalogSongDTO? { admin.catalog?.first { $0.id == id } }

    var body: some View {
        PLSheetContent(title: song?.title ?? "", onClose: done) {
            if let song {
                VStack(alignment: .leading, spacing: PLSpace.s5) {
                    PLListGroup(inset: false) {
                        PLListRow(title: "Licence", subtitle: OwnerAdminScreen.licence(song))
                        if let reference = song.licenceReference, !reference.isEmpty { PLListRow(title: "Your reference", subtitle: reference) }
                        PLListRow(title: "Copyright", subtitle: song.copyright)
                    }
                    let running = song.isRunning(at: .now)
                    Text(
                        running
                            ? "Ending the licence takes the song out of every church's Library now. A setlist that holds it keeps it."
                            : "No church sees the song in Library now. A setlist that holds it keeps it."
                    )
                    .plText(.footnote, color: PLColor.textSecondary)
                    AdminFailure(admin: admin)
                    if running {
                        PLButton(title: "End licence now", variant: .secondary, full: true) { Task { await admin.endLicence(of: song) } }
                            .disabled(admin.busy).accessibilityIdentifier("admin-catalog-end")
                    }
                    PLButton(title: "Remove from catalog", variant: .destructive, full: true) { Task { if await admin.removeCatalogSong(song) { done() } } }
                        .disabled(admin.busy).accessibilityIdentifier("admin-catalog-remove")
                }
            }
        }
        .onAppear { admin.failure = nil }
    }
}
