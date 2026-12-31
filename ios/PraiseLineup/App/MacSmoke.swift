import SwiftUI
import UIKit

/// What the Mac smoke check (`ios/Tools/mac_smoke.py`) drives: a Debug launch with `-plSmoke` opens, one after another, every panel
/// the screens on show present with `plSheet` or `plFullScreenCover`, the panels inside those too, then quits. A Mac draws a panel
/// without the presenter's objects unless they are carried to it, and no simulator shows the crash (PLS-922).
/// Each line it writes starts `PL-SMOKE`, and the script reads them from the app's standard error.
#if DEBUG && !PL_SHARE_EXTENSION
    @MainActor enum MacSmoke {
        /// A unit test turns it on to open the panels of the screens it draws, which it has no finger to tap open.
        static var isOn = CommandLine.arguments.contains("-plSmoke")
        /// `-plSmokeShots` also sends a picture of each page and panel out on standard output, which a sandboxed app can always write.
        private static let takesPictures = CommandLine.arguments.contains("-plSmokeShots")

        struct Panel {
            /// The type of view the panel shows.
            let shows: String
            let open: () -> Void
            let close: () -> Void
        }

        private static var shown: [String: (page: UUID, panels: [Panel])] = [:]
        private static var tried: Set<String> = []
        private static var started = false

        static func name(_ site: PLPanelSite) -> String { "\(site.file.split(separator: "/").last ?? ""):\(site.line)" }

        static func offer(_ site: PLPanelSite, from page: UUID, _ panels: [Panel]) {
            if !site.skipped { shown[name(site)] = (page, panels) }
        }
        /// A page made again appears before the one it replaces goes, so a page takes back only what it offered itself.
        static func withdraw(_ site: PLPanelSite, from page: UUID) { if shown[name(site)]?.page == page { shown[name(site)] = nil } }
        static var isOffering: Bool { !shown.isEmpty }
        /// The panels on offer now that show a view of this type.
        static func panels(showing view: String) -> [Panel] {
            shown.sorted { $0.key < $1.key }.flatMap(\.value.panels).filter { $0.shows.contains(view) }
        }

        static func log(_ words: String) { FileHandle.standardError.write(Data("PL-SMOKE \(words)\n".utf8)) }

        static func start() {
            guard isOn, !started else { return }
            started = true
            Task {
                // The first screen, and a panel a launch argument opens, are up by now.
                try? await Task.sleep(for: .seconds(3))
                picture("page")
                await walk()
                log("done")
                exit(0)
            }
        }

        /// Opens each panel on offer that has not been opened, and while it is up, the ones it offers itself.
        /// `beside` holds what was on offer before the panel above came up: a screen cannot present a second panel over its own first.
        private static func walk(beside: Set<String> = []) async {
            while let (site, offer) = shown.sorted(by: { $0.key < $1.key })
                .first(where: { !tried.contains($0.key) && !beside.contains($0.key) })
            {
                tried.insert(site)
                for (index, panel) in offer.panels.enumerated() {
                    log("opening \(site) \(index)")
                    let before = Set(shown.keys)
                    panel.open()
                    try? await Task.sleep(for: .seconds(1.5))
                    picture("\(site)-\(index)")
                    await walk(beside: before)
                    panel.close()
                    try? await Task.sleep(for: .seconds(1))
                }
            }
        }

        private static func picture(_ name: String) {
            guard takesPictures else { return }
            let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
            guard let window = windows.first(where: { !$0.isHidden && $0.bounds.width > 1 }) else { return }
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
            guard let png = image.pngData() else { return }
            FileHandle.standardOutput.write(Data("PL-SMOKE-PNG \(name.replacingOccurrences(of: ":", with: "-")) \(png.base64EncodedString())\n".utf8))
        }
    }
#endif
