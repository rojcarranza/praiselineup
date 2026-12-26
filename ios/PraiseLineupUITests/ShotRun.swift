import XCTest

/// One look the screenshot harnesses can take a state in. The approved pictures hold each state at the default and the largest
/// text size, in light and dark, so a layout change at either size shows as a failed test.
enum ShotVariant: String, CaseIterable {
    case lightDefault = "light-default"
    case darkDefault = "dark-default"
    case lightLargest = "light-largest"
    case darkLargest = "dark-largest"

    var dark: Bool { self == .darkDefault || self == .darkLargest }
    var largest: Bool { self == .lightLargest || self == .darkLargest }
    /// The launch arguments that put the app in this look: the appearance and a text size the person's phone would carry, in one
    /// language and region. Without them a new simulator takes the Mac's, and the region decides which day a week starts on.
    var arguments: [String] {
        [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_GB",
            "-appearance", dark ? "Dark" : "Light",
            "-UIPreferredContentSizeCategoryName", largest ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL",
        ]
    }
}

/// What the four screenshot harnesses share: where their pictures go, and whether they compare them with the approved ones.
///
/// - `PL_SHOTS_DIR` (TEST_RUNNER_PL_SHOTS_DIR): photograph each state once, as the harness always did, into that folder.
/// - `PL_SHOTS_BASELINES=check` (TEST_RUNNER_PL_SHOTS_BASELINES): photograph each steady state in all four looks and compare each with
///   the approved picture in `ios/ShotBaselines`; a difference fails the test, and the new picture and its difference are attached.
/// - `PL_SHOTS_BASELINES=record`: write the approved pictures instead of comparing. Run it only for a change meant to move the layout.
///
/// Each harness has one test for each look, so that `compare_screenshots.sh` can run different looks on two simulators at once.
/// A photograph run takes each state once, in `testLightDefault`, and the other three skip.
///
/// Check and record need the iOS version `ios/ShotBaselines/ios-version` names: iOS versions draw a symbol or place a line a fraction of a point
/// apart, which one set of pictures cannot pass.
struct ShotRun {
    enum Mode { case photograph, check, record }

    let mode: Mode
    /// The one look this test compares or records. A plain photograph takes the harness's own.
    let look: ShotVariant
    let folder: URL?
    let only: [String]

    /// The folder the approved pictures live in, next to the sources.
    static let baselineRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("ShotBaselines", isDirectory: true)

    /// Skips the test when the run was not asked for a folder or a comparison.
    static func start(_ look: ShotVariant) throws -> ShotRun {
        let env = ProcessInfo.processInfo.environment
        let only = (env["PL_SHOTS_ONLY"] ?? "").split(separator: ",").map(String.init)
        let folder = (env["PL_SHOTS_DIR"] ?? "").isEmpty ? nil : URL(fileURLWithPath: env["PL_SHOTS_DIR"]!, isDirectory: true)
        let mode: Mode
        switch env["PL_SHOTS_BASELINES"] {
        case "check": mode = .check
        case "record": mode = .record
        case let other? where !other.isEmpty: throw XCTSkip("PL_SHOTS_BASELINES is \(other); it is check or record")
        default:
            guard folder != nil else { throw XCTSkip("PL_SHOTS_DIR is not set; this harness only runs on request") }
            guard look == .lightDefault else { throw XCTSkip("A photograph run takes each state once, in testLightDefault") }
            mode = .photograph
        }
        if mode != .photograph {
            let approved = try String(contentsOf: baselineRoot.appendingPathComponent("ios-version"), encoding: .utf8)
            if let refusal = refusal(system: UIDevice.current.systemVersion, approved: approved) { throw WrongSystem(description: refusal) }
        }
        if let folder { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        return ShotRun(mode: mode, look: look, folder: folder, only: only)
    }

    struct WrongSystem: Error, CustomStringConvertible { let description: String }

    /// Why a simulator on iOS `system` cannot compare or record pictures approved on iOS `approved`; nil when it can. Only the
    /// major and minor versions count.
    static func refusal(system: String, approved: String) -> String? {
        func release(_ version: String) -> [Substring] {
            Array(version.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ".").prefix(2))
        }
        guard release(system) != release(approved) else { return nil }
        let wanted = release(approved).joined(separator: ".")
        let runtime = "com.apple.CoreSimulator.SimRuntime.iOS-" + release(approved).joined(separator: "-")
        return "The approved pictures are for iOS \(wanted) and this simulator runs iOS \(system). "
            + "Use a simulator on that version: delete this one and make it again with PL_SIM_RUNTIME=\(runtime). "
            + "To move the pictures to another version, change ios/ShotBaselines/ios-version and record them all again."
    }

    func wants(_ name: String) -> Bool { only.isEmpty || only.contains(name) }

    /// The looks to photograph a state in. Photographing keeps the harness's one look. A comparison takes this test's look, and skips
    /// a state that moves on its own (`steady` false) and a dark state, whose light twin gives the same state in both looks.
    func variants(dark: Bool, steady: Bool) -> [ShotVariant?] {
        switch mode {
        case .photograph: return [nil]
        case .check, .record: return steady && !dark ? [look] : []
        }
    }

    /// Launch arguments for a look: the harness's own appearance for a plain photograph, the variant's for a comparison.
    func arguments(dark: Bool, variant: ShotVariant?) -> [String] {
        variant?.arguments ?? ["-appearance", dark ? "Dark" : "Light"]
    }

    /// Takes the picture of the screen in front and keeps, compares or records it. `legacyName` is the file the harness has always written.
    /// With the on-screen keys up, `keyboardTop` is their top edge in points; a compared or recorded picture ends there.
    func take(_ test: XCTestCase, name: String, harness: String, legacyName: String, variant: ShotVariant?, keyboardTop: CGFloat? = nil) throws {
        let screenshot = XCUIScreen.main.screenshot()
        let png = screenshot.pngRepresentation
        switch mode {
        case .photograph:
            try png.write(to: folder!.appendingPathComponent("\(legacyName).png"))
        case .check, .record:
            guard let variant else { return }
            let key = "\(harness)-\(name)-\(variant.rawValue)"
            let url = Self.baselineRoot.appendingPathComponent(Self.deviceKey, isDirectory: true).appendingPathComponent("\(key).png")
            guard let grey = Self.reduce(png, keyboardTop: keyboardTop) else { return XCTFail("\(key): the picture could not be read") }
            if mode == .record {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                guard let pngData = grey.png() else { return XCTFail("\(key): the reduced picture could not be encoded to PNG") }
                try pngData.write(to: url)
                return
            }
            guard let data = try? Data(contentsOf: url), let approved = ShotGrey.read(png: data) else {
                return XCTFail("\(key): no approved picture at \(url.path); record one with PL_SHOTS_BASELINES=record if this state is new")
            }
            let verdict = ShotComparison.compare(approved: approved, new: grey)
            if verdict.passes { return }
            XCTFail("\(key) no longer matches its approved picture: \(verdict.summary)")
            test.add(attachment(png, "\(key) now"))
            if let difference = verdict.difference?.png() { test.add(attachment(difference, "\(key) difference")) }
            if let folder {
                let failed = folder.appendingPathComponent("failed", isDirectory: true)
                try FileManager.default.createDirectory(at: failed, withIntermediateDirectories: true)
                try png.write(to: failed.appendingPathComponent("\(Self.deviceKey)-\(key).png"))
            }
        }
    }

    private func attachment(_ png: Data, _ name: String) -> XCTAttachment {
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = .keepAlways
        return attachment
    }

    /// The device the picture was taken on, by idiom and native pixel size, so an iPhone 18 Pro never meets an iPad's approved pictures.
    static var deviceKey: String {
        let bounds = UIScreen.main.nativeBounds
        let idiom = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        return "\(idiom)-\(Int(min(bounds.width, bounds.height)))x\(Int(max(bounds.width, bounds.height)))"
    }

    static func reduce(_ png: Data, keyboardTop: CGFloat?) -> ShotGrey? {
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        return ShotGrey.reduce(png: png, statusBarPoints: pad ? 28 : 64, keyboardTopPoints: keyboardTop, scale: UIScreen.main.scale)
    }
}

extension UITestCase {
    /// Launches a picture's app and waits for `landmark`, an element of the screen its route names.
    ///
    /// The first launch of a picture run has come up on Welcome, which a routed launch skips, and the launches after it in that run did
    /// not (issue #1336, cause unknown). So a launch on Welcome is made once more, and its screen and arguments are kept with the result.
    /// Welcome both times fails and returns nil: record mode would otherwise approve it as the screen's picture. Only for a route past
    /// first run.
    func launchForPicture(_ landmark: (XCUIApplication) -> XCUIElement, timeout: TimeInterval = 30, launch: () -> XCUIApplication)
        -> XCUIApplication?
    {
        func shown() -> (app: XCUIApplication, welcome: Bool) {
            let app = launch()
            let arrived = landmark(app).waitForExistence(timeout: timeout)
            return (app, !arrived && app.buttons["Get started"].exists)
        }
        let first = shown()
        guard first.welcome else { return first.app }
        let note = XCTAttachment(string: "\(first.app.launchArguments)\n\(first.app.debugDescription)")
        note.name = "launch that came up on Welcome"
        note.lifetime = .keepAlways
        add(note)
        print("warning: a picture's launch came up on Welcome and was made again: \(first.app.launchArguments)")
        first.app.terminate()
        let second = shown()
        guard second.welcome else { return second.app }
        XCTFail("the app came up on Welcome twice: \(second.app.launchArguments)")
        second.app.terminate()
        return nil
    }
}
