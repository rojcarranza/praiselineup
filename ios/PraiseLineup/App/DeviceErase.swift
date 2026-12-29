import Domain
import Foundation
import Observation
import PracticeAudio
import WidgetKit

/// Erasing this device (`Store.wipe`: Start over, and a sign-out or an account deletion that erases) leaves none of the person's
/// choices behind, as the Start over dialog and the privacy page say: each owner forgets its own, on screen at once and on the device,
/// so the app reads as a new install now and on the next launch. What stays on purpose is in TECH-SPEC section 7.
@MainActor
struct DeviceErase {
    /// The store's file (`StoreFile.url(in:)`), nil when the store keeps none. No default, so that a new caller cannot leave the file out.
    let storeFile: URL?
    var chordTimer: ChordTimer
    var recentlyOpened: RecentlyOpened
    var settings: DisplaySettings
    var metronome: MetronomeEngine
    var stageFocus: StageFocusState
    var calendar: CalendarSync
    var push: PushModel
    var spotify: SpotifyAccount
    var playback: SpotifyPlayback
    var appStatus: AppStatusModel
    var analytics: Analytics
    var practice: PracticeModel = .shared
    var defaults: UserDefaults = DataRoot.defaults
    /// The app group's settings, which the share panel writes; nil on a build without the app group.
    var groupDefaults: UserDefaults? = ShareHandOff.groupDefaults()
    /// The app group's folder, where a song saved in the share panel waits for the app and the app keeps the lists its widget, its share
    /// panel and its notification extension read; nil on a build without the app group.
    var groupFolder: URL? = ShareHandOff.folder()
    /// Answers iOS kept for the app: `URLSession.keepingNoAnswers` keeps none, but earlier builds asked with the shared session.
    var webAnswers: URLCache = .shared
    var reloadWidgets: @MainActor () -> Void = { WidgetCenter.shared.reloadAllTimelines() }
    var appIcon: @MainActor (PLLightThemeToken) -> Void = { $0.useAppIcon() }

    /// Answers the task that tells the push registration no kind is muted any more: a signed-out device has no registration, so it
    /// sends nothing then, and the next sign-in registers with none muted.
    @discardableResult
    func run() -> Task<Void, Never> {
        forgetStoreFile()
        chordTimer.forgetAll()
        recentlyOpened.forgetAll()
        settings.forget()
        appIcon(PLLightTheme.resolved(settings.lightTheme))
        metronome.forgetChoices()
        TunerChoice.forget(in: defaults)
        TunerReference.forget(in: defaults)
        TunerSound.forget(in: defaults)
        stageFocus.forget()
        calendar.forget()
        // As Disconnect Spotify does: the recording stops before the sign-in is forgotten.
        playback.stop()
        spotify.disconnect()
        appStatus.forget()
        analytics.forgetInstall()
        ShareHandOff.forgetLastPick(in: groupDefaults)
        forgetSharedSongs()
        AppGroupLists(folder: groupFolder, reloadWidgets: reloadWidgets).forget()
        webAnswers.removeAllCachedResponses()
        push.settings.forget()
        practice.forget()
        let push = push
        return Task { await push.mutesChanged() }
    }

    /// The songs still waiting go too: the app would add them to the emptied library the next time it comes to the front.
    private func forgetSharedSongs() {
        guard let folder = groupFolder?.appendingPathComponent(ShareHandOff.songsFolder, isDirectory: true),
            FileManager.default.fileExists(atPath: folder.path)
        else { return }
        PLLog.attempt("Erasing the songs waiting from the share panel", in: PLLog.share) { try FileManager.default.removeItem(at: folder) }
    }

    /// `Store.wipe` has just saved the emptied store over the old file, but a phone with no free space refuses that write and keeps the old
    /// file, songs and all. A delete needs no space, and a launch that finds no file starts a new store, so the file goes either way.
    private func forgetStoreFile() {
        guard let storeFile, FileManager.default.fileExists(atPath: storeFile.path) else { return }
        PLLog.attempt("Erasing the store's file", in: PLLog.store) { try FileManager.default.removeItem(at: storeFile) }
    }
}

/// The three lists the app keeps in the app group's folder: for its widget, its share panel and its notification extension. The app's views write
/// each one again when what it shows changes (`keepsWidgetCurrent` and its two neighbours), but a phone with no free space refuses that write and
/// would keep the old list, titles and all. A delete needs no space, and each reader takes a missing list as a new install's.
@MainActor
final class AppGroupLists {
    /// nil on a build without the app group.
    private let folder: URL?
    private let reloadWidgets: @MainActor () -> Void
    /// The groups the phone held when the lists last caught up with them.
    private(set) var groups: Set<UUID> = []

    init(folder: URL? = ShareHandOff.folder(), reloadWidgets: @escaping @MainActor () -> Void = { WidgetCenter.shared.reloadAllTimelines() }) {
        self.folder = folder
        self.reloadWidgets = reloadWidgets
    }

    /// Takes every list away and writes it again without the group, each time a group leaves the phone: a sign-out, a sign-in the server ended, a
    /// leave or a removal. The store tells of a change just before it, so the lists catch up in a task of their own, right after.
    /// The watch on the store holds this object, so no caller has to keep it.
    func follow(_ store: Store) {
        let held = withObservationTracking {
            Set(store.groups.map(\.id))
        } onChange: { [weak store] in
            Task { @MainActor in if let store { self.follow(store) } }
        }
        let aGroupLeft = !groups.isSubset(of: held)
        groups = held
        if aGroupLeft { replace(from: store) }
    }

    /// The widgets are asked here, since `WidgetSnapshot` asks only when the list it would write has changed.
    func forget() {
        guard let folder else { return }
        delete(in: folder)
        reloadWidgets()
    }

    /// Writes every list again, also one that names no group, such as a Just me player's setlist: the views write only when a list's content changes.
    private func replace(from store: Store) {
        guard let folder else { return }
        delete(in: folder)
        PLLog.attempt("Writing the widget's lineup", in: PLLog.share) { try WidgetSnapshot.make(from: store).write(in: folder) }
        PLLog.attempt("Writing the share panel's list", in: PLLog.share) { try SharedSongsSnapshot.make(from: store).write(in: folder) }
        PLLog.attempt("Writing the reminder's song names", in: PLLog.notifications) { try ReminderSongsFile.make(from: store).write(in: folder) }
        reloadWidgets()
    }

    private func delete(in folder: URL) {
        for name in [NextDateSnapshot.fileName, AddToSnapshot.fileName, ReminderSongs.fileName] {
            let list = folder.appendingPathComponent(name)
            guard FileManager.default.fileExists(atPath: list.path) else { continue }
            PLLog.attempt("Deleting a list the app group shares", in: PLLog.share) { try FileManager.default.removeItem(at: list) }
        }
    }
}
