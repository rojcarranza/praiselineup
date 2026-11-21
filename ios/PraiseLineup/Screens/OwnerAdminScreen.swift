import SwiftUI

/// The banners at the top of the home screens (This Sunday, Practice, Lineup; PRD 6.1 H, screen 6): the owner's maintenance message and every
/// announcement running now.
/// An announcement closes for good on this phone; the maintenance message stays while the owner keeps it.
struct AppStatusBanners: View {
    @Environment(AppStatusModel.self) private var status
    @Environment(ChurchStore.self) private var store

    var body: some View {
        let announcements = status.visibleAnnouncements
        if status.maintenanceMessage != nil || !announcements.isEmpty || store.openGroupBlocked {
            VStack(spacing: PLSpace.s3) {
                if store.openGroupBlocked {
                    PLBanner(tone: .danger, title: "This group is blocked", message: String(localized: "\(store.churchName) cannot sync. Its songs and any changes you have not sent stay on this \(plDeviceName), and nothing sends until the block ends. You can leave the group from Team."))
                        .accessibilityIdentifier("group-blocked-banner")
                }
                if let message = status.maintenanceMessage {
                    PLBanner(tone: .info, title: "Maintenance", message: message)
                        .accessibilityIdentifier("maintenance-banner")
                }
                ForEach(announcements) { item in
                    PLBanner(tone: .announcement, title: item.title, message: item.body, onClose: { status.dismiss(item) })
                        .accessibilityIdentifier("app-announcement")
                }
            }
        }
    }
}

/// Screen 23, for the owner's account only: counts, announcements, the maintenance message and minimum version, feature switches and blocked groups.
struct OwnerAdminScreen: View {
    @Environment(AccountModel.self) private var account
    @Environment(ChurchStore.self) private var store
    @Environment(AppStatusModel.self) private var status
    @State private var admin: OwnerAdminModel?
    @State private var posting = false
    @State private var editingConfig = false
    @State private var editingSwitch: AdminSwitchDTO?
    @State private var addingSwitch = false
    @State private var blocking = false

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
        .refreshable { await admin?.load() }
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
            PLListGroup(header: "Blocked groups", footer: "A blocked group is refused on every route. The server tells you how many are blocked, never what is in them.") {
                PLListRow(icon: "lock", tile: .red, title: "Block or unblock a group", accessory: .chevron, action: { blocking = true })
                    .accessibilityIdentifier("admin-block")
            }
        }
        .padding(.vertical, PLSpace.s4).padding(.bottom, PLSpace.s9)
        .plSheet(isPresented: $posting, takesTyping: true) { AnnouncementSheet(admin: admin) { posting = false } }
        .plSheet(isPresented: $editingConfig, takesTyping: true) { ConfigSheet(admin: admin) { editingConfig = false } }
        .plSheet(isPresented: $addingSwitch, takesTyping: true) { NewSwitchSheet(admin: admin) { addingSwitch = false } }
        .plSheet(item: $editingSwitch, detent: .large, takesTyping: true) { item in SwitchSheet(admin: admin, key: item.key) { editingSwitch = nil } }
        .plSheet(isPresented: $blocking, detent: .large, takesTyping: true) { BlockSheet(admin: admin) { blocking = false } }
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
        return PLListGroup(header: "Maintenance and version", footer: "An app older than the minimum version is told to update. The maintenance message shows as a banner for everyone.") {
            PLListRow(icon: "settings", tile: .sky, title: "Maintenance message", subtitle: read ? (admin.config.maintenanceMessage ?? "None") : unread, accessory: .chevron, action: { editingConfig = true })
                .accessibilityIdentifier("admin-maintenance")
            PLListRow(icon: "refresh-cw", tile: .sky, title: "Minimum app version", subtitle: read ? (admin.config.minAppVersion ?? "None set") : unread, accessory: .chevron, action: { editingConfig = true })
                .accessibilityIdentifier("admin-min-version")
            if read, let applied = Self.appliedMinimum(set: admin.config.minAppVersion, applied: admin.serverMinimum) {
                PLListRow(title: "Applied now", subtitle: "\(applied), the version the server tells apps to need").accessibilityIdentifier("admin-applied-version")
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
    @State private var title = ""
    @State private var text = ""
    @State private var days: Int? = 7

    private var ready: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        PLSheetContent(title: "New announcement", onClose: done) {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                PLTextField(label: "Title", placeholder: "Update 1.2 is out", text: $title, helper: "Up to 80 characters").accessibilityIdentifier("admin-announcement-title")
                PLTextField(label: "Text", placeholder: "What everyone should know", text: $text, helper: "Up to 500 characters", multiline: true, rows: 3)
                    .accessibilityIdentifier("admin-announcement-text")
                Text("Shows for").plText(.footnote, color: PLColor.textSecondary)
                PLSegmentedControl(options: [PLOption(value: 1, label: "1 day"), PLOption(value: 7, label: "1 week"), PLOption(value: 30, label: "30 days"), PLOption(value: 0, label: "Until removed")],
                                   selection: Binding(get: { days ?? 0 }, set: { days = $0 == 0 ? nil : $0 }), compact: true)
                AdminFailure(admin: admin)
            }
        } footer: {
            PLButton(title: "Post announcement", size: .lg, full: true) {
                Task { if await admin.post(title: title.trimmingCharacters(in: .whitespacesAndNewlines), text: text.trimmingCharacters(in: .whitespacesAndNewlines), days: days) { done() } }
            }
            .disabled(!ready || admin.busy).accessibilityIdentifier("admin-post")
        }
        .onAppear { admin.failure = nil }
    }
}

private struct ConfigSheet: View {
    let admin: OwnerAdminModel
    let done: () -> Void
    @State private var message = ""
    @State private var version = ""
    @State private var filledMessage = ""
    @State private var filledVersion = ""

    /// Puts the server's values in the fields, except a field the owner has typed in since the last fill:
    /// a read that succeeds after "Read again" keeps what was typed.
    private func fill() {
        let readMessage = admin.config.maintenanceMessage ?? "", readVersion = admin.config.minAppVersion ?? ""
        if message == filledMessage { message = readMessage }
        if version == filledVersion { version = readVersion }
        filledMessage = readMessage; filledVersion = readVersion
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
                PLTextField(label: "Maintenance message", placeholder: "Back at 10:00", text: $message, helper: "Up to 300 characters. Empty clears it.", multiline: true, rows: 3)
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
        .onAppear { fill(); admin.failure = nil }
        .onChange(of: admin.configState) { _, state in if state == .read { fill() } }
    }
}

private struct NewSwitchSheet: View {
    let admin: OwnerAdminModel
    let done: () -> Void
    @State private var key = ""

    var body: some View {
        PLSheetContent(title: "New switch", onClose: done) {
            VStack(alignment: .leading, spacing: PLSpace.s5) {
                PLTextField(label: "Key", placeholder: "backing-band", text: $key, helper: "Lowercase letters, digits and _ . - only. It starts off.", mono: true)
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
    @Environment(ChurchStore.self) private var store
    @State private var version = ""
    @State private var groupID = ""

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
                                PLSwitch(isOn: Binding(get: { item.enabled }, set: { on in Task { await admin.setSwitch(key, enabled: on, minAppVersion: item.minAppVersion) } }), label: "On for everyone")
                            }
                            .accessibilityIdentifier("admin-switch-global")
                        }
                        PLTextField(label: "Only apps from version", placeholder: "No minimum", text: $version, helper: "Older apps do not offer the feature. Empty clears it.", mono: true)
                            .autocorrectionDisabled().textInputAutocapitalization(.never).accessibilityIdentifier("admin-switch-version")
                        PLButton(title: "Save version", variant: .secondary, full: true) {
                            let trimmed = version.trimmingCharacters(in: .whitespaces)
                            Task { await admin.setSwitch(key, enabled: item.enabled, minAppVersion: trimmed.isEmpty ? nil : trimmed) }
                        }
                        .disabled(admin.busy || version.trimmingCharacters(in: .whitespaces) == (item.minAppVersion ?? ""))
                        Text("Groups set apart").plText(.headline)
                        ForEach(item.churches, id: \.churchID) { own in
                            PLListRow(title: name(of: own.churchID), subtitle: own.enabled ? "On" : "Off") {
                                Button("Clear") { Task { await admin.clearSwitch(key, in: own.churchID) } }.plText(.callout, color: PLColor.danger).disabled(admin.busy)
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
        .onAppear { version = item?.minAppVersion ?? ""; admin.failure = nil }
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
            PLButton(title: "Turn on", variant: .secondary) { if let id = typedGroup { Task { if await admin.setSwitch(key, in: id, enabled: true) { groupID = "" } } } }
            PLButton(title: "Turn off", variant: .secondary) { if let id = typedGroup { Task { if await admin.setSwitch(key, in: id, enabled: false) { groupID = "" } } } }
        }
        .disabled(typedGroup == nil || admin.busy)
    }
}

/// Blocks or unblocks a group by its id. The owner's own groups are listed; any other group is entered by id.
private struct BlockSheet: View {
    let admin: OwnerAdminModel
    let done: () -> Void
    @Environment(ChurchStore.self) private var store
    @State private var groupID = ""

    private var typedGroup: UUID? { UUID(uuidString: groupID.trimmingCharacters(in: .whitespacesAndNewlines)) }

    var body: some View {
        PLSheetContent(title: "Block a group", onClose: done) {
            ScrollView {
                VStack(alignment: .leading, spacing: PLSpace.s5) {
                    Text("A blocked group's people are refused on every route under it. Unblocking brings it back.").plText(.callout, color: PLColor.textSecondary)
                    if !store.groups.isEmpty {
                        Text("Your groups").plText(.headline)
                        ForEach(store.groups) { group in
                            PLListRow(title: group.church.name, subtitle: group.summary) {
                                HStack(spacing: PLSpace.s4) {
                                    Button("Block") { Task { await admin.setBlocked(group.id, blocked: true) } }.plText(.callout, color: PLColor.danger).disabled(admin.busy)
                                    Button("Unblock") { Task { await admin.setBlocked(group.id, blocked: false) } }.plText(.callout, color: PLColor.accent).disabled(admin.busy)
                                }
                            }
                        }
                    }
                    PLTextField(label: "Another group's id", placeholder: "Paste a group id", text: $groupID, mono: true)
                        .autocorrectionDisabled().textInputAutocapitalization(.never).accessibilityIdentifier("admin-block-id")
                    HStack {
                        PLButton(title: "Block", variant: .destructive) { if let id = typedGroup { Task { if await admin.setBlocked(id, blocked: true) { groupID = "" } } } }
                            .accessibilityIdentifier("admin-block-go")
                        PLButton(title: "Unblock", variant: .secondary) { if let id = typedGroup { Task { if await admin.setBlocked(id, blocked: false) { groupID = "" } } } }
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
