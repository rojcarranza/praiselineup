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

/// The light theme, without the colours screens read. `DisplaySettings` keeps its id.
final class PLLightThemeState {
    nonisolated(unsafe) static let shared = PLLightThemeState()
    var id: String = PLLightTheme.defaultID
}
enum PLLightTheme {
    static var defaultID: String { DesignTokens.lightThemes.first { $0.isDefault }!.id }
    static func resolved(_ id: String?) -> PLLightThemeToken {
        DesignTokens.lightThemes.first { $0.id == id } ?? DesignTokens.lightThemes.first { $0.isDefault }!
    }
}
extension PLLightThemeToken {
    /// iOS keeps the icon's name; R23's cases hand the erase a closure of their own.
    @MainActor func useAppIcon() {}
}

extension PracticeModel {
    /// R23's cases hand the erase a model of their own.
    @MainActor static let shared = PracticeModel(defaults: DataRoot.defaults)
}

/// Spotify's own player, which needs its iOS kit. It keeps nothing on the device.
@MainActor
final class SpotifyPlayback {
    func stop() {}
}

/// An Apple Music song, as Listen keeps a pick of one.
struct AppleMusicTrack: Codable, Equatable, Identifiable {
    var id: String, title: String, artist: String, duration: TimeInterval
}
struct AppleMusicPlaylist: Codable, Equatable {
    var id: String
}
@MainActor
protocol AppleMusicLibrary: AnyObject {
    func search(title: String) async throws -> [AppleMusicTrack]
    func tracks(ids: [String]) async throws -> [AppleMusicTrack]
    func savePlaylist(replacing id: String?, name: String, description: String, trackIDs: [String]) async throws -> AppleMusicPlaylist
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

extension FileManager {
    /// The folder the app shares with its widget, its share panel and its notification extension. The Mac's own would sit in the real home
    /// folder, so a replay names one.
    @MainActor static var sharedWithExtensions: URL?
    func containerURL(forSecurityApplicationGroupIdentifier group: String) -> URL? { MainActor.assumeIsolated { Self.sharedWithExtensions } }

    /// Has a folder answer as on a phone with no room: a new file is refused, so an atomic save is too, and a delete works. A folder nobody may
    /// write to refuses deletes as well, so it takes an access control list.
    static func refuseNewFiles(_ refused: Bool, in folder: URL) {
        // To a folder, this list's word for a new file is write.
        let rule = refused ? "group:ABCDEFAB-CDEF-ABCD-EFAB-CDEF0000000C:everyone:12:deny:write\n" : ""
        guard let list = acl_from_text("!#acl 1\n\(rule)") else { fatalError("no access control list: errno \(errno)") }
        defer { acl_free(UnsafeMutableRawPointer(list)) }
        guard acl_set_file(folder.path, ACL_TYPE_EXTENDED, list) == 0 else { fatalError("the folder took no list: errno \(errno)") }
        let written = (try? Data().write(to: folder.appendingPathComponent("probe"), options: .atomic)) != nil
        guard written != refused else { fatalError("the folder \(refused ? "still takes" : "takes no") new files") }
        if written { try? FileManager.default.removeItem(at: folder.appendingPathComponent("probe")) }
    }
}
