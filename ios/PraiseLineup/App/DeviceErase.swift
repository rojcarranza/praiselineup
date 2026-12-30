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
    var photos: ProfilePhotos
    var practice: PracticeModel = .shared
    var defaults: UserDefaults = DataRoot.defaults
    /// The app group's settings, which the share panel writes; nil on a build without the app group.
    var groupDefaults: UserDefaults? = ShareHandOff.groupDefaults()
    /// The app group's folder, where a song saved in the share panel waits for the app and the app keeps the lists its widget, its share
    /// panel and its notification extension read; nil on a build without the app group.
    var groupFolder: URL? = ShareHandOff.folder()
    /// Answers iOS kept for the app: `URLSession.keepingNoAnswers` keeps none, but earlier builds asked with the shared session.
    var webAnswers: URLCache = .shared
    /// What earlier builds let WebKit keep of the web pages a person opened.
    var forgetWebPages: @MainActor () async -> Void = { await SharedPageWebView.clearKeptPages() }
    /// Where an import copies a PDF pasted from the clipboard.
    var temporaryFolder: URL = FileManager.default.temporaryDirectory
    var reloadWidgets: @MainActor () -> Void = { WidgetCenter.shared.reloadAllTimelines() }
    var appIcon: @MainActor (PLLightThemeToken) -> Void = { $0.useAppIcon() }

    /// Answers the task that clears the web pages and tells the push registration no kind is muted any more: a signed-out device has no
    /// registration, so it sends nothing then, and the next sign-in registers with none muted.
    @discardableResult
    func run() -> Task<Void, Never> {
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
        PastedClipboard.removeLeftCopies(in: temporaryFolder)
        photos.eraseAll()
        push.settings.forget()
        practice.forget()
        let push = push
        let pages = Task { [forgetWebPages] in await forgetWebPages() }
        return Task {
            await push.mutesChanged()
            await pages.value
        }
    }

    /// The songs still waiting go too: the app would add them to the emptied library the next time it comes to the front.
    private func forgetSharedSongs() {
        guard let folder = groupFolder?.appendingPathComponent(ShareHandOff.songsFolder, isDirectory: true),
            FileManager.default.fileExists(atPath: folder.path)
        else { return }
        PLLog.attempt("Erasing the songs waiting from the share panel", in: PLLog.share) { try FileManager.default.removeItem(at: folder) }
    }

    // MARK: Who left

    /// Keeps this device rid of whoever leaves it: `run` when it is erased, `forget` when a person or a group leaves, and at launch the end of a
    /// leave the app was stopped in. The app calls it once, before a page is drawn.
    func follow(_ store: Store) {
        store.onWiped = { run() }
        store.onLeft = { forget(allBut: $0) }
        PastedClipboard.removeLeftCopies(in: temporaryFolder)
        var stale = store.finishLeaving()
        // A sign-in the server ended shows no group.
        if case .ended = store.state.session { stale = true }
        // While the app runs `AppGroupLists` follows who leaves. It cannot see who left before this launch, and a full phone cannot write its lists.
        if stale { AppGroupLists(folder: groupFolder, reloadWidgets: reloadWidgets).forget() }
    }

    /// Forgets what is kept outside the store for a song, a date or a group this phone does not hold any more. What is kept by a recording's title
    /// is asked again when wanted, so it all goes. A file is deleted, never only written again: a phone with no free space refuses that.
    func forget(allBut held: HeldThings) {
        DeviceKeys.forget(allBut: held, in: defaults)
        chordTimer.forget(allBut: held.songs)
        recentlyOpened.forget(allBut: held.songs)
        if case .group(let id)? = ShareHandOff.lastPick(in: groupDefaults), !held.groups.contains(id.uuidString) {
            ShareHandOff.forgetLastPick(in: groupDefaults)
        }
        webAnswers.removeAllCachedResponses()
        photos.forgetLeftMembers()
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
