import Foundation

/// Owns one Listen sheet's `RecordingPicker`, runs the effects it returns, and keeps the one running search (PLS-492 change 30).
/// The two Listen views each hold one and only read `picker`; every move goes through `send`. What a search is and where a pick is kept are
/// passed in, so a test stands in for Spotify, Apple Music and the device.
@MainActor @Observable
final class RecordingPickerModel<Track: SingAlongCandidate & Equatable & Sendable> {
    typealias Picker = RecordingPicker<Track>

    private(set) var picker: Picker
    /// Runs the search for a version. Throws `RecordingPickerError`; any other error reads as the service being out of reach.
    var find: @MainActor (RecordingMode) async throws -> RecordingPickerFound<Track> = { _ in RecordingPickerFound(results: []) }
    /// Keeps, forgets or plays a pick; the view and the device own those.
    var perform: @MainActor (Picker.Effect) -> Void = { _ in }
    private var task: Task<Void, Never>?

    init(version: RecordingMode, hasSaved: Bool, canSearch: Bool, changing: Bool = false) {
        picker = Picker(version: version, hasSaved: hasSaved, canSearch: canSearch, changing: changing)
    }

    /// The only way to move the picker: applies the event and does what it asks.
    func send(_ event: Picker.Event) {
        let effects = picker.handle(event)
        // A search that is no longer the one the picker waits for stops, so a late answer does no work.
        if picker.state != .looking { task?.cancel() }
        for effect in effects {
            switch effect {
            case .search(let id, let version): startSearch(id: id, version: version)
            case .save, .forget, .playSaved: perform(effect)
            }
        }
    }

    private func startSearch(id: Int, version: RecordingMode) {
        task?.cancel()
        let find = find
        task = Task { [weak self] in
            do {
                let found = try await find(version)
                if !Task.isCancelled { self?.send(.found(search: id, found.results, failedSearches: found.failedSearches)) }
            } catch RecordingPickerError.signedOut {
                if !Task.isCancelled { self?.send(.signedOut) }
            } catch RecordingPickerError.failed(let failure) {
                if !Task.isCancelled { self?.send(.searchFailed(search: id, failure)) }
            } catch {
                if !Task.isCancelled { self?.send(.searchFailed(search: id, .unreachable)) }
            }
        }
    }

    /// The sheet left the screen: a search still running stops.
    func stop() { task?.cancel() }
}
