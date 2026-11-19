import XCTest
import SwiftUI
@testable import PraiseLineup

/// Intent (issue #165, the bug this fixes): the Settings Sync row asked PLIcon for "refresh-cw", a name its map did not hold, so the row's
/// sky tile drew no glyph. The app's screens name their icons by the design's names (`icon: "bell"`, `PLIcon(name: "pin")`); each name
/// written at a call site in the app's own sources, and each name the map holds, must draw a glyph.
final class IconTests: XCTestCase {
    private static let appSources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("PraiseLineup")

    /// Each icon name written at a call site in the app's sources, with the first place it is written.
    private func namesInTheApp() throws -> [String: String] {
        let call = try NSRegularExpression(pattern: #"(?:\bicon|\biconRight|PLIcon\(name)\s*:\s*"([^"\\]+)""#)
        var names: [String: String] = [:]
        let files = try XCTUnwrap(FileManager.default.enumerator(at: Self.appSources, includingPropertiesForKeys: nil))
        for case let file as URL in files where file.pathExtension == "swift" {
            let lines = try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n")
            for (number, line) in lines.enumerated() {
                for match in call.matches(in: line, range: NSRange(line.startIndex..., in: line)) {
                    let name = String(line[Range(match.range(at: 1), in: line)!])
                    if names[name] == nil { names[name] = "\(file.lastPathComponent):\(number + 1)" }
                }
            }
        }
        return names
    }

    /// Whether the icon puts any paint on its frame: a name that reaches no SF Symbol leaves the frame clear on every render.
    /// Under a loaded Mac the run's first render once came back clear for a symbol the system has ("a-arrow-down", whose
    /// symbol `testEveryIconIsAnAppleSymbolThisSystemHasOrTheDrawnCross` found in the same run), so a clear frame is drawn again
    /// before it counts as nothing. It is always the run's first icon, and three renders in a row came back clear too at a load
    /// average near 1000, so the tries are spread over ten seconds with the main run loop left to run between them. A name
    /// that reaches no symbol stays clear however long it waits, so the wait cannot pass a missing glyph.
    @MainActor private func draws(_ name: String) throws -> Bool {
        let deadline = Date().addingTimeInterval(10)
        repeat {
            if try paints(name) { return true }
            RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        } while Date() < deadline
        return false
    }

    @MainActor private func paints(_ name: String) throws -> Bool {
        let renderer = ImageRenderer(content: PLIcon(name: name, color: .black))
        renderer.scale = 2
        let image = try XCTUnwrap(renderer.cgImage, "\(name) rendered no picture")
        let (width, height) = (image.width, image.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = try XCTUnwrap(CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return stride(from: 3, to: pixels.count, by: 4).contains { pixels[$0] > 0 }
    }

    @MainActor func testEveryIconTheAppNamesDrawsAGlyph() throws {
        var names = try namesInTheApp()
        XCTAssertFalse(names.isEmpty, "no icon names were read from \(Self.appSources.path)")
        for name in PLIcon.symbols.keys where names[name] == nil { names[name] = "PLIcon's map" }
        for (name, place) in names.sorted(by: { $0.key < $1.key }) {
            XCTAssertTrue(try draws(name), "\(place) names the icon \"\(name)\", which draws nothing: it reaches no SF Symbol")
        }
    }
}
