import Foundation

/// The bigger starter library (PLS-347, from PLS-341's approved list, the 290 hymns of PLS-708's batch 1, the 292 of its batch 2, 10 popular songs of PLS-726, 389 hymns of its batch 3, 87 of its batch 4 and the 5 that become free on 1 January 2027): public-domain hymns, carols and spirituals, a few songs
/// that are free in one version only, C. Michael Pilato's CC BY 3.0 worship songs, and (PLS-724) Keith T Hopkins's CC BY 4.0 song and three
/// modern songs their writers put in the public domain. The chords are written by us from the public melody, or for the modern songs taken
/// from the writer's own chart or score; `StarterLibrary.json` holds the charts. It is the whole starter library: the eight first starter songs (`SampleChurch.songs`)
/// left it in PLS-445.
enum StarterLibrary {
    private struct Entry: Decodable {
        var id: String, title: String, artist: String, key: String, time: String, bpm: Int
        var credits: [String], chordPro: String
    }

    /// The charts in `StarterLibrary.json`, as starter songs. A missing or unreadable file gives no extra songs, never a crash.
    static let songs: [Song] = load(Bundle.main.url(forResource: "StarterLibrary", withExtension: "json"))

    static func load(_ url: URL?) -> [Song] {
        guard let url, let data = try? Data(contentsOf: url), let entries = try? JSONDecoder().decode([Entry].self, from: data) else { return [] }
        return entries.map {
            Song(
                id: $0.id, title: $0.title, artist: $0.artist, key: $0.key, time: $0.time, bpm: $0.bpm, starter: true,
                credits: $0.credits, chordPro: $0.chordPro, feel: nil, subdivision: "8ths", countInBars: 1)
        }
    }
}

extension Song {
    /// A song shared under an open Creative Commons licence (CC BY 3.0 or 4.0): its credits carry the licence link. The licence forbids locking the song
    /// away, so the chart can be shared as plain text (`sharedText`).
    var isOpenLicence: Bool { credits.contains { $0.contains("creativecommons.org/licenses/") } }

    /// The chart as ChordPro text (chords in brackets) under its title and writers, with the credits last, for the Share button of an openly licensed song.
    var sharedText: String { ([title, artist, "", chordPro, ""] + credits).joined(separator: "\n") }
}
