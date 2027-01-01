// Delete this event and Leave group draw their words in the danger colour (`DangerButtonColorTests`)

import SwiftUI
import XCTest

@testable import PraiseLineup

/// Intent (the design's Team and Groups screens: `<Button variant="plain" full style={{ color: 'var(--danger)' }}>`): a plain button that
/// deletes or leaves is red. Each asked for the colour from outside `PLButton`, which colours its own words, so they stayed the accent green
/// while the code read as if they were red. So this reads the colour off the page as a person sees it.
@MainActor
final class DangerButtonColorTests: XCTestCase {
    func testDeleteThisEventIsRed() async throws {
        try await check("Delete this event") { $0.nav.send(.opened(.event(WholeApp.event))) }
    }

    func testLeaveGroupIsRed() async throws {
        try await check("Leave New Life Church") { app in
            app.nav.send(.tab(.team))
            app.nav.send(.groupPage(true))
            try await app.press("Members")
        }
    }

    private func check(_ button: String, _ open: (WholeApp) async throws -> Void) async throws {
        let app = try WholeApp()
        do {
            try await open(app)
            let drawn = try await app.pixels(of: button)
            let red = try Self.count(of: PLColor.danger, in: drawn)
            let green = try Self.count(of: PLColor.accent, in: drawn)
            XCTAssertGreaterThan(red, 100, "\(button) draws no words in the danger colour; \(green) pixels are the accent's")
            XCTAssertEqual(green, 0, "\(button) draws in the accent colour")
        } catch { XCTFail("\(button): \(error)") }
        try await app.close()
    }

    /// How many pixels are this colour. Only the inside of a letter's stroke is: its edge mixes with the page.
    private static func count(of color: Color, in pixels: [[UInt8]]) throws -> Int {
        let traits = UITraitCollection(userInterfaceStyle: .light)
        let wanted = try XCTUnwrap(UIColor(color).resolvedColor(with: traits).cgColor.components).prefix(3).map { Int(($0 * 255).rounded()) }
        return pixels.count { pixel in zip(pixel, wanted).allSatisfy { abs(Int($0) - $1) <= 6 } }
    }
}
