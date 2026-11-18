import os
import QuartzCore
import SwiftUI

/// Times a tap on the tab bar: from the moment the selection changes until the first frame drawn after it, which is when the new tab is on
/// screen. The speed test (`PerformanceUITests.testTabSwitches`) reads these intervals with `XCTOSSignpostMetric`; the clock inside the app
/// leaves out the time the test needs to read the screen. One signpost name per destination, so each switch is its own measurement.
enum TabSwitchTiming {
    static let subsystem = "com.rojcarranza.praiselineup.speed"
    static let category = "TabSwitch"
    private static let signposter = OSSignposter(subsystem: subsystem, category: category)

    /// The signpost name of a switch to `section`, which the speed test names.
    static func name(to section: AppSection) -> StaticString {
        switch section {
        case .library: "ToLibrary"
        case .tools: "ToTools"
        case .sunday: "ToLineup"
        default: "ToOther"
        }
    }

    @MainActor static func begin(to section: AppSection) {
        let name = name(to: section)
        let id = signposter.makeSignpostID()
        let interval = signposter.beginInterval(name, id: id)
        FrameEnd.after { signposter.endInterval(name, interval) }
    }
}

/// Runs a block on the first display frame after now.
@MainActor private final class FrameEnd: NSObject {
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
        Binding(get: { wrappedValue }, set: { new in
            if new != wrappedValue { TabSwitchTiming.begin(to: new) }
            wrappedValue = new
        })
    }
}
