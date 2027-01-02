import Domain
import SwiftUI
import UIKit

/// Settings > Notifications (PRD 7.3 screen 22): whether this phone may notify, and each kind muted on its own.
struct NotificationsScreen: View {
    @Environment(PushModel.self) private var push
    @Environment(Store.self) private var store
    @Environment(PracticeModel.self) private var practice
    @Environment(\.openURL) private var openURL

    private var accessRow: some View {
        switch push.access {
        case .allowed:
            PLListRow(
                icon: "bell", tile: .red, title: "Notifications are on", subtitle: String(localized: "Allowed for this \(plDeviceWord) in the Settings app"),
                wholeWords: true)
        case .denied:
            PLListRow(
                icon: "bell", tile: .red, title: "Notifications are off", subtitle: "Allow them in the Settings app", accessory: .chevron, wholeWords: true,
                action: { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } })
        case .notDetermined, .unknown:
            PLListRow(
                icon: "bell", tile: .red, title: "Turn on notifications", subtitle: "You choose which kinds below", accessory: .chevron, wholeWords: true,
                action: { Task { await push.turnOn() } })
        }
    }

    /// Today's practice's daily reminder (PRD 6.2): made on this device, off until the person turns it on. Turning it on asks for notifications
    /// when the app may not send them yet.
    private var practiceReminder: some View {
        PLListGroup(
            header: "Practice",
            footer: String(localized: "Only on this \(plDeviceWord). Never while stage mode runs or in the 3 hours before a date.")
        ) {
            PLListRow(
                icon: "clock", tile: .sky, title: "Daily practice reminder",
                subtitle: push.access == .denied ? "Allow notifications in the Settings app" : "Names today's songs", wholeWords: true
            ) {
                PLSwitch(isOn: reminderOn, label: "Daily practice reminder")
            }
            .accessibilityIdentifier("practice-reminder")
            if practice.reminderOn {
                PLListRow(title: "Time", wholeWords: true) {
                    DatePicker("Time", selection: Binding(get: { reminderTime }, set: { setReminderTime($0) }), displayedComponents: .hourAndMinute)
                        .labelsHidden().environment(\.locale, GroupDate.displayLocale)
                }
                .accessibilityIdentifier("practice-reminder-time")
            }
        }
    }

    private var reminderOn: Binding<Bool> {
        Binding(
            get: { practice.reminderOn },
            set: { on in
                practice.setReminder(on: on)
                if on && push.access != .allowed { Task { await push.turnOn() } }
            })
    }

    private var reminderTime: Date {
        Calendar.current.date(bySettingHour: practice.reminderMinutes / 60, minute: practice.reminderMinutes % 60, second: 0, of: PLClock.now) ?? PLClock.now
    }

    private func setReminderTime(_ date: Date) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        practice.setReminderMinutes((parts.hour ?? 0) * 60 + (parts.minute ?? 0))
    }

    var body: some View {
        @Bindable var settings = push.settings
        ScrollView {
            VStack(spacing: 22) {
                PLListGroup(
                    footer: store.words.isBand
                        ? "A notification names your band and the kind of update, never what was posted."
                        : "A notification names your team and the kind of update, never what was posted."
                ) {
                    accessRow.accessibilityIdentifier("notifications-access")
                }
                PLListGroup(header: "Tell me when", footer: "A muted kind still shows in the app. Only the notification is skipped.") {
                    ForEach(NotificationKind.allCases) { kind in
                        let title = kind.title(isBand: store.words.isBand)
                        PLListRow(icon: kind.icon, tile: .sky, title: title, subtitle: kind.detail(isBand: store.words.isBand), wholeWords: true) {
                            PLSwitch(isOn: Binding(get: { !settings.isMuted(kind) }, set: { settings.setMuted(kind, !$0) }), label: title)
                        }
                    }
                }
                practiceReminder
            }
            .padding(.vertical, PLSpace.s4).padding(.bottom, PLSpace.s9)
        }
        .plScreenBackground()
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
        .task { await push.refreshAccess() }
    }
}
