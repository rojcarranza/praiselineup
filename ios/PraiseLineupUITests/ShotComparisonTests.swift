import UIKit
import XCTest

/// Intent (captain's plan, item 12): "compare [the harness pictures] with approved ones ... so a layout change shows as a failed
/// test". These tests need no app: they draw a chart-like page, the way the song page lays out a hymn's lines, and check that the
/// comparison passes the same layout (even with a different clock in the status bar) and fails one a line wraps or grows in.
final class ShotComparisonTests: UITestCase {
    private let size = CGSize(width: 402, height: 874)

    /// A page of hymn lines at the given text size under a status bar showing `clock`, drawn at 3x like an iPhone 18 Pro.
    private func page(textSize: CGFloat, clock: String = "9:41") -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        return UIGraphicsImageRenderer(size: size, format: format).pngData { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            clock.draw(at: CGPoint(x: 30, y: 20), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 17)])
            let style = NSMutableParagraphStyle()
            style.lineBreakMode = .byWordWrapping
            let text = "Amazing grace, how sweet the sound,\nThat saved a wretch like me.\nI once was lost, but now am found,\nWas blind, but now I see."
            text.draw(
                in: CGRect(x: 20, y: 90, width: size.width - 40, height: size.height - 120),
                withAttributes: [.font: UIFont.systemFont(ofSize: textSize), .paragraphStyle: style])
        }
    }

    private func grey(_ png: Data) throws -> ShotGrey { try XCTUnwrap(ShotGrey.reduce(png: png, statusBarPoints: 64, scale: 3)) }

    func testTheSameLayoutPassesEvenWithAnotherClock() throws {
        let verdict = ShotComparison.compare(approved: try grey(page(textSize: 22)), new: try grey(page(textSize: 22, clock: "10:07")))
        XCTAssertTrue(verdict.passes, verdict.summary)
        XCTAssertEqual(verdict.changed, 0)
    }

    func testALargerTextSizeThatWrapsALineFails() throws {
        let verdict = ShotComparison.compare(approved: try grey(page(textSize: 22)), new: try grey(page(textSize: 30)))
        XCTAssertFalse(verdict.passes, verdict.summary)
        XCTAssertNotNil(verdict.box)
    }

    func testALineMovedByTenPointsFails() throws {
        let moved = try page(textSize: 22).withTextShifted(by: 10, size: size)
        let verdict = ShotComparison.compare(approved: try grey(page(textSize: 22)), new: try grey(moved))
        XCTAssertFalse(verdict.passes, verdict.summary)
    }

    /// The same page over on-screen keys from 560 points down, with or without the globe key a second keyboard adds.
    private func typingPage(textSize: CGFloat, globe: Bool) throws -> Data {
        let image = try XCTUnwrap(UIImage(data: page(textSize: textSize)))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        return UIGraphicsImageRenderer(size: size, format: format).pngData { context in
            image.draw(in: CGRect(origin: .zero, size: size))
            UIColor.lightGray.setFill()
            context.fill(CGRect(x: 0, y: 560, width: size.width, height: size.height - 560))
            UIColor.black.setFill()
            if globe { context.fill(CGRect(x: 24, y: 800, width: 40, height: 40)) }
        }
    }

    private func typingGrey(textSize: CGFloat = 22, globe: Bool, keyboardTop: CGFloat?) throws -> ShotGrey {
        let png = try typingPage(textSize: textSize, globe: globe)
        return try XCTUnwrap(ShotGrey.reduce(png: png, statusBarPoints: 64, keyboardTopPoints: keyboardTop, scale: 3))
    }

    func testAnotherSetOfKeyboardsPassesWhenTheKeysAreLeftOut() throws {
        let whole = ShotComparison.compare(
            approved: try typingGrey(globe: true, keyboardTop: nil), new: try typingGrey(globe: false, keyboardTop: nil))
        XCTAssertFalse(whole.passes, "the globe key is large enough to fail a whole-screen comparison: \(whole.summary)")
        let above = ShotComparison.compare(
            approved: try typingGrey(globe: true, keyboardTop: 560), new: try typingGrey(globe: false, keyboardTop: 560))
        XCTAssertEqual(above.changed, 0, above.summary)
    }

    func testALayoutChangeAboveTheKeysStillFails() throws {
        let verdict = ShotComparison.compare(
            approved: try typingGrey(globe: true, keyboardTop: 560), new: try typingGrey(textSize: 30, globe: true, keyboardTop: 560))
        XCTAssertFalse(verdict.passes, verdict.summary)
    }

    func testKeysThatStandElsewhereFail() throws {
        let verdict = ShotComparison.compare(
            approved: try typingGrey(globe: false, keyboardTop: 560), new: try typingGrey(globe: false, keyboardTop: 500))
        XCTAssertFalse(verdict.passes, verdict.summary)
    }

    func testAnApprovedPictureSurvivesBeingWrittenAndRead() throws {
        let original = try grey(page(textSize: 22))
        let read = try XCTUnwrap(ShotGrey.read(png: try XCTUnwrap(original.png())))
        XCTAssertEqual(read.pixels, original.pixels)
    }

    func testAPictureOfAnotherSizeFails() throws {
        let small = ShotGrey(width: 10, height: 10, pixels: [UInt8](repeating: 255, count: 100))
        XCTAssertFalse(ShotComparison.compare(approved: small, new: try grey(page(textSize: 22))).passes)
    }

    /// The version file ends with a newline, and a simulator can report a patch release.
    func testASimulatorOnTheApprovedIOSVersionMayCompare() {
        XCTAssertNil(ShotRun.refusal(system: "27.3", approved: "27.3\n"))
        XCTAssertNil(ShotRun.refusal(system: "27.3.1", approved: "27.3"))
    }

    func testASimulatorOnAnotherIOSVersionIsToldWhichOneToUse() throws {
        let refusal = try XCTUnwrap(ShotRun.refusal(system: "27.2", approved: "27.3\n"))
        XCTAssertTrue(refusal.contains("iOS 27.3 and this simulator runs iOS 27.2"), refusal)
        XCTAssertTrue(refusal.contains("SimRuntime.iOS-27-3"), refusal)
    }
}

extension Data {
    /// The same page drawn lower: the layout change a taller row above it would make.
    fileprivate func withTextShifted(by points: CGFloat, size: CGSize) throws -> Data {
        let image = try XCTUnwrap(UIImage(data: self))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        return UIGraphicsImageRenderer(size: size, format: format).pngData { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            image.draw(in: CGRect(x: 0, y: points, width: size.width, height: size.height), blendMode: .normal, alpha: 1)
        }
    }
}
