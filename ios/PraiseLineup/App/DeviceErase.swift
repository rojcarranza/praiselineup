import Domain
import Foundation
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
        stageFocus.forget()
        calendar.forget()
        // As Disconnect Spotify does: the recording stops before the sign-in is forgotten.
        playback.stop()
        spotify.disconnect()
        appStatus.forget()
        analytics.forgetInstall()
        ShareHandOff.forgetLastPick(in: groupDefaults)
        forgetSharedSongs()
        forgetPublishedLists()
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

    /// The app writes each list again from the emptied store, but a phone with no free space refuses that write and would keep the old list,
    /// titles and all. A delete needs no space, and each reader takes a missing list as a new install's. The widgets are asked here, since
    /// `WidgetSnapshot` asks only when the list it would write has changed.
    private func forgetPublishedLists() {
        guard let groupFolder else { return }
        for name in [NextDateSnapshot.fileName, AddToSnapshot.fileName, ReminderSongs.fileName] {
            let list = groupFolder.appendingPathComponent(name)
            guard FileManager.default.fileExists(atPath: list.path) else { continue }
            PLLog.attempt("Erasing a list the app group shares", in: PLLog.share) { try FileManager.default.removeItem(at: list) }
        }
        reloadWidgets()
    }

    /// `Store.wipe` has just saved the emptied store over the old file, but a phone with no free space refuses that write and keeps the old
    /// file, songs and all. A delete needs no space, and a launch that finds no file starts a new store, so the file goes either way.
    private func forgetStoreFile() {
        guard let storeFile, FileManager.default.fileExists(atPath: storeFile.path) else { return }
        PLLog.attempt("Erasing the store's file", in: PLLog.store) { try FileManager.default.removeItem(at: storeFile) }
    }
}
