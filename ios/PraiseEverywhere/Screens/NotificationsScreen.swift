import SwiftUI
import UIKit

/// Settings > Notifications (PRD 7.3 screen 22): whether this phone may notify, and each kind muted on its own.
struct NotificationsScreen: View {
    @Environment(PushModel.self) private var push
    @Environment(\.openURL) private var openURL

    private var accessRow: some View {
        switch push.access {
        case .allowed:
            PEListRow(icon: "bell", iconBg: PEColor.palette("red-500"), title: "Notifications are on", subtitle: "Allowed for this phone in the Settings app")
        case .denied:
            PEListRow(icon: "bell", iconBg: PEColor.palette("red-500"), title: "Notifications are off", subtitle: "Allow them in the Settings app", accessory: .chevron,
                      action: { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } })
        case .notDetermined, .unknown:
            PEListRow(icon: "bell", iconBg: PEColor.palette("red-500"), title: "Turn on notifications", subtitle: "You choose which kinds below", accessory: .chevron,
                      action: { Task { await push.turnOn() } })
        }
    }

    var body: some View {
        @Bindable var settings = push.settings
        ScrollView {
            VStack(spacing: 22) {
                PEListGroup(footer: "A notification names your team and the kind of update, never what was posted.") {
                    accessRow.accessibilityIdentifier("notifications-access")
                }
                PEListGroup(header: "Tell me when", footer: "A muted kind still shows in the app. Only the notification is skipped.") {
                    ForEach(NotificationKind.allCases) { kind in
                        PEListRow(icon: kind.icon, iconBg: PEColor.palette("sky-500"), title: kind.title, subtitle: kind.detail) {
                            PESwitch(isOn: Binding(get: { !settings.isMuted(kind) }, set: { settings.setMuted(kind, !$0) }), label: kind.title)
                        }
                    }
                }
            }
            .padding(.vertical, PESpace.s4).padding(.bottom, PESpace.s9)
        }
        .background(PEColor.bgApp)
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
        .task { await push.refreshAccess() }
    }
}
