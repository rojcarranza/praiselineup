import ChordKit
import Domain
import Foundation

// The names the shipped files take from screens, the calendar, sign-in and the player, which the cases never use or only pass along.
// Nothing here decides anything about a key, a capo, a view or a tempo.

struct ChartChordTarget: Hashable {
    var anchor: InkAnchor
    var chord: String
    var mark: ChordMarkKind?
    var offset: Int
    var teamChord: String { if case .play(let team) = mark { team } else { chord } }
}

struct ChartWordTarget: Hashable {
    var anchor: InkAnchor
    var offset: Int
    var text: String
    var chord: String?
    var mark: ChordMarkKind?
}

enum ChartChordPick: Hashable {
    case playAnother(ChartChordTarget)
    case change(ChartChordTarget)
    case add(ChartWordTarget)
    case changeAdded(ChartChordTarget)
}

enum SongScreen {
    enum Setlist: Hashable {
        case nextDate
        case date(String)
    }
}

struct PLProgressLabel: Hashable {}
extension SongProgress { var label: PLProgressLabel { PLProgressLabel() } }

func plLocalizedString(_ text: String) -> String { text }
func plRoleText(_ role: String) -> String { role }

enum GoogleSignIn {
    struct Credential: Equatable { var idToken: String, nonce: String }
}

@MainActor
final class ProfilePhotos {
    nonisolated static let defaultDirectory: URL? = nil
    init(store: Store, client: APIClient, directory: URL?) {}
    func refresh() {}
    func keep(own data: Data, version: Int, of userID: UUID) {}
    func forget(_ userID: UUID) {}
    func eraseAll() {}
}

struct CalendarGroup: Equatable {
    var services: [GroupDate]
    var team: String
    var events: [GroupEvent] = []
    var church = ""
    var renamedKeys: [String: String] = [:]
    static func keys(services: [String: String]?, events: [String: String]?) -> [String: String] { [:] }
}

enum DeviceKeys {
    static func renameSong(from old: String, to new: String, in defaults: UserDefaults) {}
    static func renameDate(from old: String, to new: String, in defaults: UserDefaults) {}
    static func forgetAll(in defaults: UserDefaults) {}
}

/// No recording plays in the cases, so nothing is ever timed.
@MainActor
final class ChordTimer {
    typealias Outcome = ChordTimingMachine.Outcome
    func outcome(for song: Song) -> Outcome? { nil }
    func timedChart(_ chordPro: String, for song: Song) -> ChordProSong { ChordPro.parse(chordPro) }
}

/// No date in the cases has a link.
enum SpotifyListen {
    static func parse(_ text: String) -> URL? { nil }
}
