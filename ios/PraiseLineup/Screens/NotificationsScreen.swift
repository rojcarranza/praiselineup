import SwiftUI
import UIKit

/// Settings > Notifications (PRD 7.3 screen 22): whether this phone may notify, and each kind muted on its own.
struct NotificationsScreen: View {
    @Environment(PushModel.self) private var push
    @Environment(\.openURL) private var openURL

    private var accessRow: some View {
        switch push.access {
        case .allowed:
            PLListRow(icon: "bell", tile: .red, title: "Notifications are on", subtitle: String(localized: "Allowed for this \(plDeviceWord) in the Settings app"), wholeWords: true)
        case .denied:
            PLListRow(icon: "bell", tile: .red, title: "Notifications are off", subtitle: "Allow them in the Settings app", accessory: .chevron, wholeWords: true,
                      action: { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } })
        case .notDetermined, .unknown:
            PLListRow(icon: "bell", tile: .red, title: "Turn on notifications", subtitle: "You choose which kinds below", accessory: .chevron, wholeWords: true,
                      action: { Task { await push.turnOn() } })
        }
    }

    var body: some View {
        @Bindable var settings = push.settings
        ScrollView {
            VStack(spacing: 22) {
                PLListGroup(footer: "A notification names your team and the kind of update, never what was posted.") {
                    accessRow.accessibilityIdentifier("notifications-access")
                }
                PLListGroup(header: "Tell me when", footer: "A muted kind still shows in the app. Only the notification is skipped.") {
                    ForEach(NotificationKind.allCases) { kind in
                        PLListRow(icon: kind.icon, tile: .sky, title: kind.title, subtitle: kind.detail, wholeWords: true) {
                            PLSwitch(isOn: Binding(get: { !settings.isMuted(kind) }, set: { settings.setMuted(kind, !$0) }), label: kind.title)
                        }
                    }
                }
            }
            .padding(.vertical, PLSpace.s4).padding(.bottom, PLSpace.s9)
        }
        .plScreenBackground()
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
        .task { await push.refreshAccess() }
    }
}
