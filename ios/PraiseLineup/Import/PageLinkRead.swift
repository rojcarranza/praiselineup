import Domain
import Foundation

/// Reading the chord page whose web address sits alone in the song editor's chart box (PLS-1190, part pasted-link): the page is loaded on this
/// device in the share panel's own hidden web view, read with the panel's own script, and the song it shows comes back as the panel would save it.
/// Nothing is sent anywhere but the page's own request.
enum PageLinkReading {
    /// The song the page at `source` shows, or why it gave none: `needsConnection` when the page would not load, `noChords` when it loaded and
    /// holds no chord chart. Tests hand it a saved page; the editor hands it the typed link.
    @MainActor
    static func read(_ source: SharedPageWebView.Source, script: String) async -> Result<Song, ShareImport.Problem> {
        do {
            let page = try await SharedPageWebView.read(source, script: script)
            guard let song = page.song else { return .failure(.noChords) }
            return .success(song)
        } catch SharedPageWebView.Failure.needsConnection {
            return .failure(.needsConnection)
        } catch {
            return .failure(.noChords)
        }
    }

    /// The live reading of a typed or pasted link, with the `SharePage.js` the app carries beside the share panel's own copy.
    @MainActor
    static func read(link url: URL) async -> Result<Song, ShareImport.Problem> {
        guard let script = Bundle.main.url(forResource: "SharePage", withExtension: "js").flatMap({ try? String(contentsOf: $0, encoding: .utf8) }) else {
            return .failure(.noChords)
        }
        return await read(.link(url), script: script)
    }
}

/// The editor's Read this page, as one value (the state-machine rules of `docs/state-machines/build-plan.md`): idle, reading one address, or a
/// reading that failed for that address. `handle(_:)` makes every move and says what the screen must do. A box changed while a page is being read
/// drops the reading, and an answer for any other address than the one being read is ignored, so what the person typed is never replaced
/// by a page they stopped asking for (model rule 7).
struct PageLinkRead: Equatable {
    enum Phase: Equatable {
        case idle
        case reading(String)
        case failed(ShareImport.Problem, address: String)
    }

    enum Event {
        /// The person tapped Read this page over this text.
        case tap(text: String)
        case finished(address: String, Result<Song, ShareImport.Problem>)
        /// The chart box now holds this text.
        case boxChanged(String)
    }

    enum Effect {
        case read(URL)
        /// Put the song in the editor, in place of the address the box held when the person tapped.
        case fill(Song, address: String)
    }

    private(set) var phase = Phase.idle

    var isReading: Bool { if case .reading = phase { true } else { false } }
    var problem: ShareImport.Problem? { if case .failed(let problem, _) = phase { problem } else { nil } }

    @discardableResult
    mutating func handle(_ event: Event) -> [Effect] {
        switch event {
        case .tap(let text):
            let address = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !isReading, SongTextReading.isWebAddress(address), let url = URL(string: address) else { return [] }
            phase = .reading(address)
            return [.read(url)]
        case .finished(let address, let result):
            guard case .reading(let waiting) = phase, waiting == address else { return [] }
            switch result {
            case .success(let song):
                phase = .idle
                return [.fill(song, address: address)]
            case .failure(let problem):
                phase = .failed(problem, address: address)
                return []
            }
        case .boxChanged(let text):
            let now = text.trimmingCharacters(in: .whitespacesAndNewlines)
            switch phase {
            case .idle: break
            case .reading(let address), .failed(_, let address): if now != address { phase = .idle }
            }
            return []
        }
    }
}
