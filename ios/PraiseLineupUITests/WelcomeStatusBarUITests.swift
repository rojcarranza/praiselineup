import XCTest

/// Intent (issue #291): when the app looks light, Welcome's status bar (time, signal, battery) draws in light colours that read clearly on
/// its dark green page. Welcome draws itself dark whatever the app's look, and with Settings > Appearance on Light the status bar followed
/// the app's light look instead, drawing black on the green. The next first-run page, How will you play?, sits on the app's own light page
/// again, so its status bar goes back to dark. Both ways to a light app on a phone in light appearance are read: Appearance on Automatic,
/// and Appearance on Light.
final class WelcomeStatusBarUITests: UITestCase {
    func testStatusBarReadsOnWelcomeAndTheNextPageInLightAppearance() throws {
        let device = XCUIDevice.shared
        let phone = device.appearance
        addTeardownBlock { device.appearance = phone }
        device.appearance = .light
        for setting in ["Automatic", "Light"] {
            let look = "Appearance \(setting) on a phone in light appearance"
            let app = XCUIApplication()
            app.launchArguments = ["-plResetStore", "-plRoute", "welcome", "-appearance", setting]
            app.launch()
            let logo = app.images["PraiseLineup"]
            XCTAssertTrue(logo.waitForExistence(timeout: 8), "Welcome did not open")
            try expectClockReads(above: logo.frame.minY, on: "Welcome", look: look, in: app)
            app.buttons["Get started"].tap()
            let back = app.buttons["Back"]
            XCTAssertTrue(app.staticTexts["How will you play?"].waitForExistence(timeout: 5), "Get started did not open How will you play?")
            XCTAssertTrue(back.waitForExistence(timeout: 5), "How will you play? shows no Back button")
            try expectClockReads(above: back.frame.minY, on: "How will you play?", look: look, in: app)
            back.tap()
            XCTAssertTrue(logo.waitForExistence(timeout: 5), "Back did not return to Welcome")
            try expectClockReads(above: logo.frame.minY, on: "Welcome again", look: look, in: app)
            app.terminate()
        }
    }

    /// Reads the status bar's clock against the page under it until it reads at 4.5:1 or better, the contrast WCAG asks of body text, for up
    /// to three seconds, since the bar fades between its dark and light looks as a page changes. A failure attaches the last picture.
    private func expectClockReads(above top: CGFloat, on page: String, look: String, in app: XCUIApplication) throws {
        XCTAssertGreaterThan(top, 20, "the page's first element sits under the status bar")
        let deadline = Date().addingTimeInterval(3)
        var picture = XCUIScreen.main.screenshot()
        var reading: StatusBarClockReading
        do {
            reading = try StatusBarClockReading(picture, above: top, of: app)
            while reading.ratio < 4.5, Date() < deadline {
                picture = XCUIScreen.main.screenshot()
                reading = try StatusBarClockReading(picture, above: top, of: app)
            }
        } catch {
            let attachment = XCTAttachment(screenshot: picture)
            attachment.name = "\(page), \(look)"
            attachment.lifetime = .keepAlways
            add(attachment)
            throw error
        }
        if let dir = ProcessInfo.processInfo.environment["PL_SHOTS_DIR"] {
            let name = "status-bar \(page) \(look)".lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
            try picture.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name.joined(separator: "-") + ".png"))
        }
        if reading.ratio < 4.5 {
            let attachment = XCTAttachment(screenshot: picture)
            attachment.name = "\(page), \(look)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        XCTAssertGreaterThanOrEqual(
            reading.ratio, 4.5,
            "\(page), \(look): the status bar's clock (\(reading.clockHex)) reads at "
                + "\(String(format: "%.2f", reading.ratio)):1 on the page's \(reading.pageHex)")
    }
}

/// The status bar's clock on a picture of the screen, read against the page under it. The clock sits in the left third of the bar on an
/// iPhone and an iPad alike, clear of the camera in the middle of an iPhone's bar. The band above `top`, a point on the page's first
/// element, holds the bar and some of the page's top margin: the page's colour is the one most of the band's left third shows, and the
/// clock is the pixel there that differs most from it, so the edge pixels the glyphs' smoothing blends with the page never decide it.
struct StatusBarClockReading {
    /// sRGB values from 0 to 255.
    let page: [Int]
    let clock: [Int]
    var ratio: Double { RowTileReading.contrast(clock, page) }
    var pageHex: String { Self.hex(page) }
    var clockHex: String { Self.hex(clock) }

    init(_ picture: XCUIScreenshot, above top: CGFloat, of app: XCUIApplication) throws {
        let image = try XCTUnwrap(picture.image.cgImage)
        let (width, height) = (image.width, image.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = try XCTUnwrap(
            CGContext(
                data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        func rgb(_ x: Int, _ y: Int) -> [Int] {
            let i = (y * width + x) * 4
            return [Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2])]
        }
        let scale = CGFloat(width) / app.frame.width
        let (columns, rows) = (width / 3, min(height, Int(top * scale)))
        var counts: [Int: Int] = [:]
        for y in 0..<rows {
            for x in 0..<columns {
                let c = rgb(x, y)
                counts[c[0] << 16 | c[1] << 8 | c[2], default: 0] += 1
            }
        }
        let packed = try XCTUnwrap(counts.max { $0.value < $1.value }?.key)
        page = [packed >> 16, packed >> 8 & 255, packed & 255]
        var strongest = (ratio: 1.0, color: page)
        for y in 0..<rows {
            for x in 0..<columns {
                let c = rgb(x, y)
                let r = RowTileReading.contrast(c, page)
                if r > strongest.ratio { strongest = (r, c) }
            }
        }
        clock = strongest.color
    }

    private static func hex(_ color: [Int]) -> String { "#" + color.map { String(format: "%02X", $0) }.joined() }
}
