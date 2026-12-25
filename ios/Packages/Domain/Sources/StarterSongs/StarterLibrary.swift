import Domain
import Foundation

/// The bigger starter library (PLS-347, from PLS-341's approved list, the 290 hymns of PLS-708's batch 1, the 292 of its batch 2, 10 popular songs of PLS-726, 389 hymns of its batch 3, 87 of its batch 4 and the 5 that become free on 1 January 2027): public-domain hymns, carols and spirituals, a few songs
/// that are free in one version only, C. Michael Pilato's CC BY 3.0 worship songs, and (PLS-724) Keith T Hopkins's CC BY 4.0 song and three
/// modern songs their writers put in the public domain. The chords are written by us from the public melody, or for the modern songs taken
/// from the writer's own chart or score; `StarterLibrary.json` holds the charts. It is the whole starter library: the eight first starter songs (`SampleGroup.songs`)
/// left it in PLS-445.
public enum StarterLibrary: Sendable {
    private struct Entry: Decodable {
        var id: String, title: String, artist: String, key: String, time: String, bpm: Int
        var credits: [String], chordPro: String
    }

    /// The charts in `StarterLibrary.json`, as starter songs. A missing or unreadable file gives no extra songs, never a crash.
    public static let songs: [Song] = load(Bundle.module.url(forResource: "StarterLibrary", withExtension: "json"))

    public static func load(_ url: URL?) -> [Song] {
        guard let url, let data = try? Data(contentsOf: url), let entries = try? JSONDecoder().decode([Entry].self, from: data) else { return [] }
        return entries.map {
            Song(
                id: $0.id, title: $0.title, artist: $0.artist, key: $0.key, time: $0.time, bpm: $0.bpm, starter: true,
                credits: $0.credits, chordPro: $0.chordPro, feel: nil, subdivision: "8ths", countInBars: 1)
        }
    }
}

extension SampleGroup {
    /// The starter library the Starter songs switch lists: StarterLibrary.json (PLS-347), without the eight first starter songs (PLS-445).
    public static let allStarters: [Song] = StarterLibrary.songs

    /// Every song the app carries, for looking one up by id: the retired eight, then the starter library.
    public static let bundled: [Song] = retired + allStarters
}
