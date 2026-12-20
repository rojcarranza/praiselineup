import Foundation

/// Why Listen's search did not give a list, in what a person needs to know, not in a service's words. The view words each one for its service.
enum RecordingPickerFailure: Equatable {
    /// The service said so, in words a person reads (Spotify's own).
    case service(String)
    /// The service could not be reached.
    case unreachable
    /// One or two of the sing-along version's three searches failed and the rest found nothing, so "none found" would not be true.
    case someSearchesFailed

    /// What a person reads; `unreachable` is the service's own words for being out of reach.
    func message(unreachable: String) -> String {
        switch self {
        case .service(let text): text
        case .unreachable: unreachable
        case .someSearchesFailed: String(localized: "Some searches could not finish. Check your connection and try again.")
        }
    }
}

/// What a search throws so the picker knows what to do: the service ended the sign-in, or it failed for a reason a person reads.
enum RecordingPickerError: Error, Equatable {
    case signedOut
    case failed(RecordingPickerFailure)
}

/// The answer of one finished search: the list a person picks from, and how many of the searches behind it failed.
struct RecordingPickerFound<Track: SingAlongCandidate & Sendable>: Sendable {
    var results: [SingAlongResult<Track>]
    var failedSearches = 0
}

/// Listen's pick of a recording, written once for Spotify and for Apple Music (PLS-492 change 30). It holds which version is picked for (the
/// recording or its sing-along version), whether this device has a saved pick for it, and what the sheet shows: the saved pick, a search
/// running, its results, nothing found, a failed search, or no way to search yet. `handle` is the only function that moves it, and returns
/// what the view has to do (run the search, save, forget, play); the compiler refuses a write to it from outside.
struct RecordingPicker<Track: SingAlongCandidate & Equatable & Sendable>: Equatable {
    typealias Result = SingAlongResult<Track>

    enum State: Equatable {
        /// A saved pick is shown with Play here, Change and Forget.
        case saved
        /// A search runs. Nothing is said about its result until it answers.
        case looking
        case results([Result])
        case nothingFound
        case searchFailed(RecordingPickerFailure)
        /// Spotify ended the sign-in during a search: Listen tells the person, and Apple Music takes over.
        case signedOut
        /// The service cannot search yet (Apple Music has not been allowed, or its access is still being read). `changing`: the person asked to
        /// change a saved pick, so the results show when it can.
        case cannotSearchYet(changing: Bool)
    }

    enum Event {
        /// Listen opened, or the service's access was read. `changing`: open on the results with the saved pick kept aside (the strip's Change).
        case opened(version: RecordingMode, hasSaved: Bool, canSearch: Bool, changing: Bool)
        /// The shown version changed; the other version's pick is loaded.
        case versionChanged(version: RecordingMode, hasSaved: Bool)
        case playTapped
        case changeTapped
        case keepTapped
        /// A search answered; `search` is the number of the search it answers.
        case found(search: Int, [Result], failedSearches: Int)
        case searchFailed(search: Int, RecordingPickerFailure)
        case picked(Track)
        case forgot
        case signedOut
        /// Whether the service can search now (Apple Music was allowed, or lost its access).
        case accessChanged(canSearch: Bool)
    }

    enum Effect: Equatable {
        /// Run the search for this version; answer with `found` or `searchFailed` carrying `id`.
        case search(id: Int, version: RecordingMode)
        case save(Track, RecordingMode)
        case forget(RecordingMode)
        /// Play the saved pick of this version, from the device's store: the pick just made, or the one Play here is on.
        case playSaved(RecordingMode)
    }

    private(set) var version: RecordingMode
    private(set) var state: State = .saved
    /// This device has a playable pick for `version`.
    private(set) var hasSaved: Bool
    private(set) var canSearch: Bool
    /// The number of the latest search: an answer to an older one, or to one the person left, is late and changes nothing.
    private(set) var search = 0

    /// The state a sheet opens on, before its first move: the view never draws a state it has to replace at once.
    init(version: RecordingMode, hasSaved: Bool, canSearch: Bool, changing: Bool = false) {
        self.version = version
        self.hasSaved = hasSaved
        self.canSearch = canSearch
        _ = begin(changing: changing)
    }

    /// Whether the sheet shows the picker (a search and its results) and not the saved pick.
    var isPicking: Bool { state != .saved }

    /// The sheet says it is looking: a search runs, or one starts as soon as the service can search.
    var isLooking: Bool {
        switch state {
        case .looking, .cannotSearchYet: true
        default: false
        }
    }

    /// Keep the saved pick is offered while the picker is up over one.
    var canKeep: Bool { hasSaved && isPicking }

    @discardableResult
    mutating func handle(_ event: Event) -> [Effect] {
        switch event {
        case .opened(let version, let hasSaved, let canSearch, let changing):
            self.version = version
            self.hasSaved = hasSaved
            self.canSearch = canSearch
            return begin(changing: changing)
        case .versionChanged(let version, let hasSaved):
            self.version = version
            self.hasSaved = hasSaved
            return begin(changing: false)
        case .playTapped:
            guard state == .saved, hasSaved else { return [] }
            return [.playSaved(version)]
        case .changeTapped:
            guard state == .saved, hasSaved else { return [] }
            return begin(changing: true)
        case .keepTapped:
            guard hasSaved else { return [] }
            // The search that was running is late from now on, and its error goes with it.
            search += 1
            state = .saved
            return []
        case .found(let number, let results, let failed):
            guard number == search, state == .looking else { return [] }
            state = !results.isEmpty ? .results(results) : failed > 0 ? .searchFailed(.someSearchesFailed) : .nothingFound
            return []
        case .searchFailed(let number, let failure):
            guard number == search, state == .looking else { return [] }
            state = .searchFailed(failure)
            return []
        case .picked(let track):
            guard case .results = state else { return [] }
            hasSaved = true
            search += 1
            state = .saved
            return [.save(track, version), .playSaved(version)]
        case .forgot:
            hasSaved = false
            // Forgetting from the saved view goes to the search for another; from the picker it only drops the pick behind it.
            return state == .saved ? [.forget(version)] + begin(changing: false) : [.forget(version)]
        case .signedOut:
            canSearch = false
            search += 1
            state = .signedOut
            return []
        case .accessChanged(let canSearch):
            self.canSearch = canSearch
            if canSearch {
                guard case .cannotSearchYet(let changing) = state else { return [] }
                return begin(changing: changing)
            }
            guard state == .looking else { return [] }
            search += 1
            state = .cannotSearchYet(changing: hasSaved)
            return []
        }
    }

    /// Opens on the saved pick, or on a search: the one rule every opening shares.
    private mutating func begin(changing: Bool) -> [Effect] {
        if hasSaved && !changing {
            search += 1
            state = .saved
            return []
        }
        guard canSearch else {
            search += 1
            state = .cannotSearchYet(changing: changing)
            return []
        }
        search += 1
        state = .looking
        return [.search(id: search, version: version)]
    }
}

/// The searches of Listen's picker, written once for both services: the recording is one title search, the sing-along version three.
enum RecordingPickerSearch {
    static func run<Track: SingAlongCandidate & Sendable>(
        version: RecordingMode, title: String, chartKey: String, singerKeys: [String],
        fetch: @escaping @Sendable (String) async throws -> [Track]
    ) async throws -> RecordingPickerFound<Track> {
        switch version {
        case .recording:
            return RecordingPickerFound(results: try await fetch(title).map { SingAlongResult(track: $0, key: nil, match: .other) })
        case .singAlong:
            let gathered = try await SingAlong.gatherCounting(SingAlong.queries(title: title), fetch: fetch)
            return RecordingPickerFound(
                results: SingAlong.merge(gathered.lists, songTitle: title, chartKey: chartKey, singerKeys: singerKeys),
                failedSearches: gathered.failed)
        }
    }
}
