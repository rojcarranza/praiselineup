import Foundation

/// A reference recording a leader attaches to one setlist song: Spotify, Apple Music or YouTube. It opens as an https address, which the
/// service's own app takes when it is installed and the browser when it is not. Nothing else is accepted, so a link never leads off to a
/// stranger's site (PRD 6.1 D).
struct ReferenceLink: Hashable, Identifiable {
    enum Service: String {
        case spotify, appleMusic, youTube
        var name: String {
            switch self {
            case .spotify: "Spotify"
            case .appleMusic: "Apple Music"
            case .youTube: "YouTube"
            }
        }
        var icon: String {
            switch self {
            case .spotify, .appleMusic: "music-2"
            case .youTube: "play"
            }
        }
    }

    let service: Service
    let url: URL
    var id: String { url.absoluteString }

    /// A link as pasted from a share sheet; nil for anything that is not one of the three services. Surrounding space and a ?si= style
    /// tracker (Spotify's) are cleaned off; YouTube keeps `v` and `list`, Apple Music keeps `i` (the track in an album).
    static func parse(_ text: String) -> ReferenceLink? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let spotify = SpotifyListen.parse(text) { return ReferenceLink(service: .spotify, url: spotify) }
        guard var parts = URLComponents(string: text), parts.scheme?.lowercased() == "https", let host = parts.host?.lowercased(), parts.user == nil,
            parts.port == nil
        else { return nil }
        let service: Service
        var keep: Set<String> = []
        switch host {
        case "music.apple.com":
            service = .appleMusic
            keep = ["i"]
            guard parts.path.count > 1 else { return nil }
        case "youtube.com", "www.youtube.com", "m.youtube.com", "music.youtube.com":
            service = .youTube
            keep = ["v", "list"]
            let isWatch = parts.path == "/watch" && parts.queryItems?.contains { $0.name == "v" && !($0.value ?? "").isEmpty } == true
            let isOther = parts.path.hasPrefix("/playlist") || parts.path.hasPrefix("/shorts/") || parts.path.hasPrefix("/embed/")
            guard isWatch || (isOther && parts.path.count > 8) else { return nil }
        case "youtu.be":
            service = .youTube
            guard parts.path.count > 1 else { return nil }
        default: return nil
        }
        parts.queryItems = parts.queryItems?.filter { keep.contains($0.name) }
        if parts.queryItems?.isEmpty == true { parts.queryItems = nil }
        parts.fragment = nil
        guard let url = parts.url else { return nil }
        return ReferenceLink(service: service, url: url)
    }

    /// The links in a list of stored addresses, in order, without repeats; an address that no longer parses is dropped.
    static func links(_ stored: [String]?) -> [ReferenceLink] {
        var seen: Set<String> = []
        return (stored ?? []).compactMap { parse($0) }.filter { seen.insert($0.id).inserted }
    }

    // MARK: On the server

    /// The server keeps one text for a lineup song's note and has no field for links, so a song's links ride as the last lines of that note,
    /// one address to a line. Another phone, and the web app, show the addresses as plain text.
    static func serverNotes(note: String?, links stored: [String]?) -> String? {
        let lines = links(stored).map(\.id)
        let note = (note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let all = ([note].filter { !$0.isEmpty } + lines).joined(separator: "\n")
        return all.isEmpty ? nil : all
    }

    /// The note and links in a server note: its trailing lines that are links leave the note, in order.
    static func split(serverNotes text: String) -> (note: String?, links: [String]?) {
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var found: [String] = []
        while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty || parse(last) != nil {
            if let link = parse(last) { found.insert(link.id, at: 0) }
            lines.removeLast()
        }
        let note = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return (note.isEmpty ? nil : note, found.isEmpty ? nil : found)
    }
}
