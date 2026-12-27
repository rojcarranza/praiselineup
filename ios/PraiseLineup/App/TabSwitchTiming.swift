import QuartzCore
import SwiftUI
import os

/// Times a tap on the tab bar: from the moment the selection changes until the frame that draws the new tab's content, which is when the new
/// tab is on screen. The speed test (`PerformanceUITests.testTabSwitches`) reads these intervals with `XCTOSSignpostMetric`; the clock inside the app
/// leaves out the time the test needs to read the screen. One signpost name per destination, so each switch is its own measurement.
@MainActor enum TabSwitchTiming {
    static let subsystem = "com.rojcarranza.praiselineup.speed"
    static let category = "TabSwitch"
    private static let signposter = OSSignposter(subsystem: subsystem, category: category)

    /// The signpost name of a switch to `section`, which the speed test names.
    static func name(to section: AppSection) -> StaticString {
        switch section {
        case .library: "ToLibrary"
        case .tools: "ToTools"
        case .lineup: "ToLineup"
        default: "ToOther"
        }
    }

    /// The switch under way to each tab: its signpost interval stays open until the tab's content has been built and drawn. Ending it on the
    /// first frame after the tap read 0.15 ms where Library at 2,000 songs took 242 ms, as the content is built after that frame (PLS-743).
    private static var open: [AppSection: (state: OSSignpostIntervalState, number: Int)] = [:]
    private static var switches = 0

    static func begin(to section: AppSection) {
        if let stale = open[section] { signposter.endInterval(name(to: section), stale.state) }
        switches += 1
        let number = switches
        open[section] = (signposter.beginInterval(name(to: section), id: signposter.makeSignpostID()), number)
        // A tab that never reports its content leaves the interval open: it ends here, long past the ceiling, so the test fails on it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { MainActor.assumeIsolated { if open[section]?.number == number { end(section) } } }
    }

    /// The tab's content appeared; its switch ends on the next frame, when it is drawn.
    static func arrived(at section: AppSection) {
        guard open[section] != nil else { return }
        FrameEnd.after { end(section) }
    }

    #if DEBUG
        /// How often each tab was drawn: a hidden tab that a switch draws again shows nowhere but in the time the switch takes.
        private(set) static var draws: [AppSection: Int] = [:]
    #endif

    static func drew(_ section: AppSection) {
        #if DEBUG
            draws[section, default: 0] += 1
        #endif
    }

    private static func end(_ section: AppSection) {
        guard let interval = open.removeValue(forKey: section) else { return }
        signposter.endInterval(name(to: section), interval.state)
    }
}

/// Runs a block on the first display frame after now.
@MainActor final class FrameEnd: NSObject {
    private var link: CADisplayLink?
    private var block: (() -> Void)?
    private static var live: Set<FrameEnd> = []

    static func after(_ block: @escaping () -> Void) {
        let end = FrameEnd()
        end.block = block
        let link = CADisplayLink(target: end, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        end.link = link
        live.insert(end)
    }

    @objc private func tick() {
        link?.invalidate()
        link = nil
        block?()
        block = nil
        Self.live.remove(self)
    }
}

extension Binding where Value == AppSection {
    /// This binding, starting the clock when a tab is picked that is not the one showing.
    @MainActor func timed() -> Binding<AppSection> {
        Binding(
            get: { wrappedValue },
            set: { new in
                if new != wrappedValue { TabSwitchTiming.begin(to: new) }
                wrappedValue = new
            })
    }
}

extension Binding where Value == String {
    /// This binding, starting `LibraryTiming`'s clock as the text is set: before SwiftUI builds the list for it, which an `onChange` is not.
    /// `name` is the signpost's own, so each searched list is its own measurement (`AddSearch` for Add from library).
    @MainActor func timedSearch(_ name: StaticString = "Search") -> Binding<String> {
        Binding(
            get: { wrappedValue },
            set: { new in
                if new != wrappedValue { LibraryTiming.searched(new, as: name) }
                wrappedValue = new
            })
    }

    /// This binding, starting `EditorTiming`'s clock as the text is set, as `timedSearch` does: before SwiftUI rebuilds the song editor for it.
    @MainActor func timedKey(_ name: StaticString) -> Binding<String> {
        Binding(
            get: { wrappedValue },
            set: { new in
                if new != wrappedValue { EditorTiming.typed(as: name) }
                wrappedValue = new
            })
    }
}

/// Times a key typed into the song editor, a letter or a delete: from the change of the text until the second frame drawn after it, when the
/// editor has been rebuilt for it and drawn, as `LibraryTiming` times a search. The nightly speed journeys read these intervals
/// (`PerformanceUITests.testSongEditorChartTyping`, `testSongEditorTitleTyping`): `EditorChartKey` for the chart, `EditorFieldKey` for the title
/// and the other credits.
@MainActor enum EditorTiming {
    private static let signposter = OSSignposter(subsystem: TabSwitchTiming.subsystem, category: "Editor")

    static func typed(as name: StaticString) {
        let interval = signposter.beginInterval(name, id: signposter.makeSignpostID())
        FrameEnd.after { FrameEnd.after { signposter.endInterval(name, interval) } }
    }
}

/// Times a letter typed into Library's search: from the change of the text until the second frame drawn after it, when the list has been
/// built for it and drawn (the first frame comes before SwiftUI builds the view). The nightly Library journeys read these intervals
/// (`PerformanceUITests.testLibraryAt2000Songs`); an empty search is not timed, as it only brings the list back.
@MainActor enum LibraryTiming {
    private static let signposter = OSSignposter(subsystem: TabSwitchTiming.subsystem, category: "Library")

    static func searched(_ query: String, as name: StaticString = "Search") {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        let interval = signposter.beginInterval(name, id: signposter.makeSignpostID())
        FrameEnd.after { FrameEnd.after { signposter.endInterval(name, interval) } }
    }
}

/// Times a sheet's opening with a long list: from the change that presents it until the second frame after its content appears, when the
/// list has been built and drawn (PLS-1116: Add from library took 4.9 s with the Songbook's 1,182 songs). The nightly sheet journeys read
/// these intervals (`PerformanceUITests.testAddFromLibrary`, `testBuildASetlist`), one signpost name per sheet.
@MainActor enum SheetTiming {
    private static let signposter = OSSignposter(subsystem: TabSwitchTiming.subsystem, category: "Sheet")
    private static var open: [String: OSSignpostIntervalState] = [:]

    static func begin(_ name: StaticString) {
        let key = "\(name)"
        if let stale = open[key] { signposter.endInterval(name, stale) }
        open[key] = signposter.beginInterval(name, id: signposter.makeSignpostID())
    }

    /// The sheet's content appeared.
    static func drawn(_ name: StaticString) {
        let key = "\(name)"
        guard let state = open.removeValue(forKey: key) else { return }
        FrameEnd.after { FrameEnd.after { signposter.endInterval(name, state) } }
    }
}
