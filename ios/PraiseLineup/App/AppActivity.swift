import SwiftUI

/// What the app is still doing that a test must not act before: changes on their way to the server, a sync round, a song file being read.
/// A Debug build shows it as the accessibility element `pl-idle` (`IdleReadout`), whose label reads "idle" or "busy" followed by what is
/// going, and a UI test waits on it (`XCUIApplication.waitUntilIdle`) instead of sleeping for the longest time the work could take.
struct AppActivity: Equatable {
    /// Groups holding changes that are queued or on their way to the server.
    var groupsSaving = 0
    /// A sync round is running, or a change's short pause before its round has not ended.
    var syncing = false
    /// Song files are being read (the review that follows is the person's to open, so it is not work).
    var importing = false
    /// Sync rounds that have ended since this launch: a test that needs "a later round" waits for this to move.
    var syncRounds = 0

    var isIdle: Bool { groupsSaving == 0 && !syncing && !importing }

    /// The label of `pl-idle`: "idle rounds=3", or "busy saves=1 sync rounds=3".
    var readout: String {
        var parts = [isIdle ? "idle" : "busy"]
        if groupsSaving > 0 { parts.append("saves=\(groupsSaving)") }
        if syncing { parts.append("sync") }
        if importing { parts.append("import") }
        parts.append("rounds=\(syncRounds)")
        return parts.joined(separator: " ")
    }

    /// The rounds count in a `pl-idle` label, or nil for a label of something else.
    static func rounds(inReadout readout: String) -> Int? {
        readout.firstMatch(of: #/(?:^| )rounds=(\d+)$/#).flatMap { Int($0.1) }
    }
}

extension AppActivity {
    @MainActor init(store: ChurchStore, sync: SyncEngine, imports: ImportRunHost) {
        groupsSaving = store.groupsWithWaitingChanges.count
        syncing = sync.status.isRunning || sync.isFlushPending
        if case .reading = imports.run.state { importing = true }
        syncRounds = sync.status.rounds
    }
}

#if DEBUG
    /// The Debug build's `pl-idle` element, a 2 point square in the top corner that draws nothing.
    struct IdleReadout: View {
        @Environment(ChurchStore.self) private var store
        @Environment(SyncEngine.self) private var sync
        @Environment(ImportRunHost.self) private var imports

        var body: some View {
            Color.clear.frame(width: 2, height: 2).accessibilityElement()
                .accessibilityIdentifier("pl-idle").accessibilityLabel(AppActivity(store: store, sync: sync, imports: imports).readout)
        }
    }
#endif
