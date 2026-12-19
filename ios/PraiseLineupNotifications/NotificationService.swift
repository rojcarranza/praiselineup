import UserNotifications

/// Names the songs of a day-before reminder (PLS-331) before the phone shows it. The server sends "2 songs not marked Ready yet"
/// with the songs' ids and `mutable-content`, so no song title goes through Apple's push service; this extension swaps in the titles
/// the app keeps in the shared folder (`ReminderSongs`). Any other push, or a reminder whose songs this phone does not know, is shown
/// as the server sent it.
final class NotificationService: UNNotificationServiceExtension {
    override func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
        guard let body = ReminderSongs.read()?.body(userInfo: request.content.userInfo),
            let content = request.content.mutableCopy() as? UNMutableNotificationContent
        else {
            contentHandler(request.content)
            return
        }
        content.body = body
        contentHandler(content)
    }
}
