import ChordKit
import Domain
import Foundation

// The names the shipped files take from screens, the calendar, sign-in and the player, which the programs never use or only pass along.
// Nothing here decides anything a rule is about.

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

/// The app's tabs, which `PushModel` names for where a tap on a push goes. No replay taps one.
enum AppSection: Hashable { case lineup, team }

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

enum DeviceKeys {
    static func renameSong(from old: String, to new: String, in defaults: UserDefaults) {}
    static func renameDate(from old: String, to new: String, in defaults: UserDefaults) {}
    static func forgetAll(in defaults: UserDefaults) {}
}

/// This phone's Apple Music pick, as Listen keeps it. R24's replay hands the timer its recording, so nothing is picked or searched here.
struct AppleMusicTrack: Codable, Equatable {
    var id: String, title: String, artist: String, duration: TimeInterval
}

enum RecordingMode { case recording }

struct RememberedRecordings {
    func appleTrack(for songID: String, mode: RecordingMode) -> AppleMusicTrack? { nil }
}

@MainActor
final class AppleMusicPlayback {
    enum Access { case unknown, ready }
    @MainActor final class Library {
        func tracks(ids: [String]) async throws -> [AppleMusicTrack] { [] }
    }
    let access = Access.unknown, library = Library()
    func refreshAccess() async {}
}

/// No date here has a link.
enum SpotifyListen {
    static func parse(_ text: String) -> URL? { nil }
}
extension ReferenceLink {
    var appleMusicSongID: String? { nil }
}

extension FileManager {
    /// The folder the app shares with its widget, its share panel and its notification extension. The Mac's own would sit in the real home
    /// folder, so a replay names one.
    @MainActor static var sharedWithExtensions: URL?
    func containerURL(forSecurityApplicationGroupIdentifier group: String) -> URL? { MainActor.assumeIsolated { Self.sharedWithExtensions } }
}
