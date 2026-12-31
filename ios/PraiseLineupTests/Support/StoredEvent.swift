import Foundation

/// The one event of a church the server holds, in the live server's shape (`Contract/event-create.json`).
final class StoredEvent {
    var fields: [String: Any]?
    var title: String? { fields?["title"] as? String }
    var json: String { fields.map { String(decoding: try! JSONSerialization.data(withJSONObject: $0), as: UTF8.self) } ?? "" }

    /// The backend's `createEvent`, for a key it has not seen.
    func create(_ body: Data, id: String) {
        fields = ["id": id]
        change(body)
        fields?["clientID"] = nil
    }

    /// The backend's `updateEvent`: a field the body leaves out stays, and an end sent as null goes.
    func change(_ body: Data) {
        let sent = try! JSONSerialization.jsonObject(with: body) as! [String: Any]
        fields?.merge(sent) { $1 }
        if sent["endsAt"] is NSNull { fields?["endsAt"] = nil }
        fields?["updatedAt"] = "2036-11-01T10:00:00Z"
    }
}
