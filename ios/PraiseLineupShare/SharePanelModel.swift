import Foundation
import Observation
import UniformTypeIdentifiers
import os

/// What the panel shows and does: the page's reading, the Add to pick and the hand-over. The moves are `ShareImport`'s; this only feeds it and
/// carries out what it asks.
@MainActor @Observable
final class SharePanelModel {
    private(set) var machine: ShareImport
    let snapshot: AddToSnapshot?
    /// The site the page came from, for the line over the title.
    private(set) var site = ""
    private let close: () -> Void

    init(close: @escaping () -> Void) {
        let snapshot = AddToSnapshot.read()
        self.snapshot = snapshot
        machine = ShareImport(target: snapshot?.valid(ShareHandOff.lastPick()) ?? .mine)
        self.close = close
    }

    var state: ShareImport.State { machine.state }
    var target: ShareTarget { machine.target }
    var alreadyHeld: Bool { machine.alreadyHeld }

    func send(_ event: ShareImport.Event) {
        for effect in machine.handle(event) {
            switch effect {
            case .hand(let file):
                do { try ShareHandOff.write(file) } catch {
                    // The panel is its own target without `PLLog`, so the logger is made here.
                    Logger(subsystem: "com.rojcarranza.praiselineup", category: "share").error(
                        "The saved song could not be handed to the app: \(error.localizedDescription, privacy: .public)"
                    )
                }
            // Only a target the person chose is ticked next time.
            case .remember(let pick): if snapshot?.asksWhere == true { ShareHandOff.remember(pick) }
            case .close: close()
            }
        }
    }

    // MARK: Reading what was shared

    func start(items: [NSExtensionItem]) async {
        let page = await SharePageLoader.page(from: items)
        switch page {
        case .failure(let problem): send(.failed(problem))
        case .success(let page):
            if let host = URL(string: page.url)?.host { site = host.replacingOccurrences(of: "www.", with: "") }
            guard let candidate = page.candidate(), candidate.isComplete, let song = candidate.song else {
                send(.failed(.noChords))
                return
            }
            send(.read(song, heldIn: snapshot?.libraries(holding: song) ?? []))
        }
    }
}
