import Foundation

/// A song as the church keeps it. The chart is ChordPro text (tech spec principle 2); every view is computed from it.
struct Song: Identifiable, Hashable, Codable {
    var id: String
    var title: String
    var artist: String
    /// The written key, one of the design's 12 names.
    var key: String
    /// Time signature, "3/4".
    var time: String
    /// The team tempo.
    var bpm: Int
    var starter = false
    var combined = false
    /// Writers, copyright line, CCLI lines, printed under the chart.
    var credits: [String] = []
    /// Sections, chords, lyrics and notes in ChordPro.
    var chordPro: String
    /// The leader's note for Sunday, shown to drummers and in stage mode.
    var stageNote: String?
    /// Drummer's feel line and subdivision ("8ths").
    var feel: String?
    var subdivision: String?
    var countInBars = 1
    /// Added by a Just me player for themselves: it counts toward the 30 free songs and never goes to a group on its own.
    var own: Bool?
    /// When a Just me player last saved this own song, to the second; Plus sync keeps the newest copy across devices.
    var changedAt: Date?
    /// On an own song: the copy each group got of it, the copy's song id by the group's id. A group date's setlist plays that copy
    /// whenever the song is picked again, instead of a new copy each time (PLS-517). It travels with the own song to the person's other devices.
    var groupCopies: [String: String]?
    /// Taken out of the library but still used by a setlist or lineup, which keeps playing it. Hidden from lists; never counts toward the 30 free songs.
    var archived: Bool?

    var beatsPerBar: Int { Int(time.split(separator: "/").first ?? "4") ?? 4 }
    var chart: ChordProSong { ChordPro.parse(chordPro) }
    /// The key of the recording people play along with, when a leader has set it (`{original_key: ...}` in the chart, so it syncs with the song).
    /// `key` stays the written key of the chart.
    var originalKey: String? {
        guard let raw = chart.meta["original_key"] else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard Note.parse(trimmed) != nil else { return nil }
        return KeyNames.normalized(trimmed)
    }
    /// The key each singer leads this song in ("Anna Visser: G"), kept in the chart like the original key so it syncs with the song.
    var singerKeys: [SingerKey] { chart.singerKeys.map { $0.inMode(of: key) } }
    /// The key saved for this person, if any.
    func singerKey(for person: String?) -> SingerKey? {
        guard let person else { return nil }
        return singerKeys.first { $0.isFor(person) }
    }
    /// A web search for the song's original key, for the leader to read off and set by hand.
    var originalKeySearch: URL? { Self.originalKeySearch(title: title, writers: artist) }
    static func originalKeySearch(title: String, writers: String) -> URL? {
        var c = URLComponents(string: "https://duckduckgo.com/")
        c?.queryItems = [URLQueryItem(name: "q", value: [title, writers, "original key"].filter { !$0.isEmpty }.joined(separator: " "))]
        return c?.url
    }
    /// "John Newton · 3/4 · 72 BPM"; a song without writers reads "4/4 · 80 BPM" (PLS-50).
    var subtitle: String { [artist, time, "\(bpm) BPM"].filter { !$0.isEmpty }.joined(separator: " · ") }
}

/// New Life Church's songs: the five public-domain hymns charted in the design (PRD 7.5, PRE-9 assumption) and three traditional
/// folk songs. They were the first starter songs; PLS-445 took them out of the starter library, so no list offers them (`retired`).
/// The app keeps their charts for the sample church's Sunday, which pictures and tests play, and so a setlist, lineup or mark that
/// already uses one keeps playing it.
enum SampleChurch {
    static let churchName = "New Life Church"
    static let ccliLicence = "CCLI Licence 1234567"

    static let songs: [Song] = [
        Song(id: "holy", title: "Holy, Holy, Holy", artist: "Reginald Heber", key: "D", time: "4/4", bpm: 92, starter: true,
             credits: ["Words: Reginald Heber (1826) · Music: John B. Dykes (1861)", "Public domain · Starter library", ccliLicence],
             chordPro: """
             {start_of_verse: Verse 1}
             [D]Holy, holy, [Bm]holy! [G]Lord God Al[D]mighty!
             {comment: keys only}
             Early in the [A]morning our [D]song shall rise to [A]Thee;
             [D]Holy, holy, [Bm]holy, [G]merciful and [D]mighty!
             [G]God in three [D]Persons, [A]blessèd Trini[D]ty!
             {end_of_verse}

             {start_of_verse: Verse 2}
             {comment: full band}
             [D]Holy, holy, [Bm]holy! [G]All the saints a[D]dore Thee,
             Casting down their [A]golden crowns a[D]round the glassy [A]sea;
             {end_of_verse}

             {chorus: Verse 1}
             """,
             stageNote: "Keys pad intro, 4 bars. Full band from verse 2.", feel: "Straight 8ths · toms build into verse 2", subdivision: "8ths", countInBars: 1),
        Song(id: "fount", title: "Come Thou Fount", artist: "Robert Robinson", key: "D", time: "3/4", bpm: 90, starter: true,
             credits: ["Words: Robert Robinson (1758)", "Public domain · Starter library"],
             chordPro: """
             {start_of_verse: Verse 1}
             [D]Come, Thou Fount of [G]every [D]blessing,
             Tune my heart to [A]sing Thy [D]grace;
             [D]Streams of mercy, [G]never [D]ceasing,
             Call for songs of [A]loudest [D]praise.
             {end_of_verse}

             {start_of_chorus: Chorus}
             {comment: build}
             [G]Teach me some me[D]lodious sonnet,
             [G]Sung by flaming [A]tongues a[D]bove.
             {end_of_chorus}
             """,
             stageNote: "Ruth: brushes on verse 1, sticks from the chorus.", feel: "Brushes verse 1, sticks from the chorus", subdivision: "8ths", countInBars: 1),
        Song(id: "vision", title: "Be Thou My Vision", artist: "Traditional Irish", key: "D", time: "3/4", bpm: 84, starter: true,
             credits: ["Words: Irish, tr. Mary E. Byrne (1905)", "Public domain · Starter library"],
             chordPro: """
             {start_of_verse: Verse 1}
             [D]Be Thou my [G]vision, O [D]Lord of my [A]heart;
             [D]Naught be all [G]else to me, [D]save that Thou [A]art.
             [Bm]Thou my best [G]thought, by [D]day or by [A]night,
             [G]Waking or [D]sleeping, Thy [A]presence my [D]light.
             {comment: slow down, hold last chord}
             {end_of_verse}
             """,
             stageNote: "Pray after this song. Keys hold a pad into It Is Well.", feel: "Gentle 6-feel · rides on cymbals", subdivision: "Triplets", countInBars: 1),
        Song(id: "well", title: "It Is Well with My Soul", artist: "Horatio Spafford", key: "C", time: "4/4", bpm: 76, starter: true,
             credits: ["Words: Horatio G. Spafford (1873) · Music: Philip P. Bliss (1876)", "Public domain · Starter library"],
             chordPro: """
             {start_of_verse: Verse 1}
             When [C]peace like a [F]river at[C]tendeth my way,
             When [C]sorrows like [Am]sea billows [D7]roll;[G]
             [C]Whatever my [F]lot, Thou hast [C]taught me to [Am]say,
             It is [C]well, it is [G7]well with my [C]soul.
             {end_of_verse}

             {start_of_chorus: Chorus}
             {comment: build}
             It is [C]well [G]with my [C]soul,
             It is [F]well, it is [G]well with my [C]soul.
             {end_of_chorus}

             {start_of_verse: Verse 3}
             My [C]sin, oh, the [F]bliss of this [C]glorious thought!
             {comment: softly here}
             My [C]sin, not in [Am]part but the [D7]whole,[G]
             {end_of_verse}

             {chorus: Chorus}
             """,
             stageNote: "Last chorus a cappella. Watch Anna for the cut-off.", feel: "Half-time chorus · out on last chorus", subdivision: "8ths", countInBars: 2),
        Song(id: "grace", title: "Amazing Grace", artist: "John Newton", key: "G", time: "3/4", bpm: 72, starter: true,
             credits: ["Words: John Newton (1779)", "Public domain · Starter library", ccliLicence],
             chordPro: """
             {start_of_verse: Verse 1}
             A[G]mazing [G7]grace, how [C]sweet the [G]sound
             {x_beats: 3 3 3 3}
             That [G]saved a [Em]wretch like [D]me!
             {x_beats: 3 3 6}
             {comment: softly here}
             I [G]once was [G7]lost, but [C]now am [G]found;
             {x_beats: 3 3 3 3}
             Was [G]blind, but [D]now I [G]see.
             {x_beats: 3 3 6}
             {end_of_verse}

             {start_of_verse: Verse 2}
             'Twas [G]grace that [G7]taught my [C]heart to [G]fear,
             {x_beats: 3 3 3 3}
             And [G]grace my [Em]fears re[D]lieved;
             {x_beats: 3 3 6}
             How [G]precious [G7]did that [C]grace ap[G]pear
             {x_beats: 3 3 3 3}
             The [G]hour I [D]first be[G]lieved.
             {x_beats: 3 3 6}
             {end_of_verse}

             {start_of_verse: Verse 3}
             {comment: drums out}
             Through [G]many [G7]dangers, [C]toils and [G]snares,
             {x_beats: 3 3 3 3}
             I [G]have al[Em]ready [D]come;
             {x_beats: 3 3 6}
             'Tis [G]grace hath [G7]brought me [C]safe thus [G]far,
             {x_beats: 3 3 3 3}
             And [G]grace will [D]lead me [G]home.
             {x_beats: 3 3 6}
             {end_of_verse}

             {chorus: Verse 1}
             """,
             stageNote: "Anna on capo 2. Slow and gentle.", feel: "Cross-stick waltz · drums out verse 3", subdivision: "8ths", countInBars: 1),
        // Traditional folk songs for Just me and bands (PRD 7.5). Each one's words passed the copyright check in PRD 8 (section 8, "Copyright check of the traditional songs").
        Song(id: "wayfaring", title: "Wayfaring Stranger", artist: "Traditional", key: "Em", time: "4/4", bpm: 72, starter: true,
             credits: ["Traditional American folk song", "Public domain · Starter library"],
             chordPro: """
             {start_of_verse: Verse 1}
             I'm a [Em]poor wayfaring [Am]stranger,
             A-[Em]traveling through this [B7]world of woe;
             Yet [Em]there's no sickness, [Am]toil nor danger
             In [G]that bright land to [D]which I [Em]go.
             {end_of_verse}

             {start_of_chorus: Chorus}
             I'm [Em]going there to [Am]see my father,
             I'm [G]going there no [D]more to [Em]roam;
             I'm [Em]only going [Am]over Jordan,
             I'm [G]only going [D]over [Em]home.
             {end_of_chorus}
             """,
             stageNote: nil, feel: "Slow and steady, one strum to a beat", subdivision: "8ths", countInBars: 1),
        Song(id: "scarborough", title: "Scarborough Fair", artist: "Traditional", key: "Am", time: "3/4", bpm: 96, starter: true,
             credits: ["Traditional English ballad", "Public domain · Starter library"],
             chordPro: """
             {start_of_verse: Verse 1}
             Are you [Am]going to Scar[G]borough [Am]Fair?
             [C]Parsley, [Am]sage, rose[G]mary and [Am]thyme;
             Re[C]member me to [G]one who lives [Am]there,
             For [C]she once was a [G]true love of [Am]mine.
             {end_of_verse}
             """,
             stageNote: nil, feel: "Gentle waltz, fingerpicked", subdivision: "8ths", countInBars: 1),
        Song(id: "river-pray", title: "Down to the River to Pray", artist: "Traditional", key: "D", time: "4/4", bpm: 80, starter: true,
             credits: ["Traditional American spiritual", "Public domain · Starter library"],
             chordPro: """
             {start_of_verse: Verse 1}
             As I [D]went down in the [G]river to [D]pray,
             Stud[D]ying about that [A]good old way,
             And [D]who shall wear the [G]starry [D]crown?
             Good [D]Lord, show me the [A]way, [D]
             {end_of_verse}

             {start_of_chorus: Chorus}
             O sisters, let's go [D]down, let's go [G]down, come on [D]down,
             O sisters, let's go [D]down, [A]down in the river to [D]pray.
             {end_of_chorus}
             """,
             stageNote: nil, feel: "Easy 8ths, claps on 2 and 4", subdivision: "8ths", countInBars: 1),
    ]

    /// The starter library the Starter songs switch lists: StarterLibrary.json (PLS-347), without the eight above (PLS-445).
    static let allStarters: [Song] = StarterLibrary.songs

    /// The eight above as the library carries them: archived, so every list leaves them out, while a setlist or lineup that uses one
    /// still plays it.
    static let retired: [Song] = songs.map { song in
        var s = song
        s.archived = true
        return s
    }

    /// Every song the app carries, for looking one up by id: the retired eight, then the starter library.
    static let bundled: [Song] = retired + allStarters
}
