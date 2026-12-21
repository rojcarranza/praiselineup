import SwiftUI

/// What a test launch does to the song it opens (pictures and UI tests), put in the environment by `AppDependencies`; empty for the app a
/// person holds.
struct SongLaunch: Sendable {
    /// The song the launch route opens; nothing below applies to another song.
    var songID: String?
    /// `playing=1`: the click plays.
    var playing = false
    /// `loop=<section>`: loops that section (its place in the chart, from 0) once the click plays.
    var loopSection: Int?
    /// `ladder=1`: the tempo ladder is on with the loop.
    var ladder = false
    /// `focus=1`: the chart opens in focus.
    var focus = false
    /// `page=<n>`: the page the chart opens on.
    var page: Int?
    /// `edit=me` or `edit=all`: Edit chart opens in that scope.
    var edit: String?
    /// `sheet=key|capo|display|sound|order|chord:<name>`: that sheet opens.
    var sheet: String?
}

extension EnvironmentValues {
    @Entry var songLaunch = SongLaunch()
}
