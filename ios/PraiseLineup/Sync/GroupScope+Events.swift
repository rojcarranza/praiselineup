import Domain
import Foundation

extension GroupScope {
    /// Creates a church event or saves the words of it edited here, from the store as it stands now. A new one goes with its local id as the key,
    /// so a first save the phone gave up on is answered with the event the server already has instead of making a second; the local id then
    /// becomes the server's, and an edit made since goes as a change (`Store.applyEventSaved`). An event the server no longer has (404) is
    /// dropped here too, once `refusal` tells that the person is still in the group, and the edit of it is refused: it was not saved.
    func sendEvent(_ id: String, by api: APIClient, refusal: (APIError) async throws -> APIError) async throws {
        guard let event = on({ $0.eventToSend(id) }) ?? nil else { return }
        if event.isOnServer {
            guard let words = on({ $0.state.sync?.unsentEventWords[id] }) ?? nil else { return }
            do {
                let (dto, again): (GroupEventDTO, UnansweredSave?) = try await save(
                    .patch, "\(path)/events/\(id)", body: GroupEventPatch(event: event, words: words), by: api, refusal: refusal)
                on { store in
                    // First, while the phone still holds the words that were sent.
                    store.eventHeard(words, of: event)
                    if again != nil { store.mutate { $0.takeEvent(dto) } }
                }
            } catch let error as APIError where error.refusesChange {
                let known = try await refusal(error)
                on { if known.isNotFound { $0.dropGroupEvent(id) } else { $0.eventHeard(words, of: event) } }
                throw known
            }
            return
        }
        let body = GroupEventBody(title: event.title, startsAt: event.startsAt, endsAt: event.endsAt, place: event.place, note: event.note, clientID: event.id)
        let dto: GroupEventDTO = try await api.value(.post, "\(path)/events", body: body)
        on { $0.applyEventSaved(dto, replacing: id) }
    }
}
