import SwiftUI
import UIKit

extension View {
    /// While `on` (Draw is on where Apple's tool picker floats), the tab bar steps aside from the picker's pen button, which floats over the
    /// bar's leading end on an iPhone and would hide its first tab, Sunday: the bar narrows to start beside the button, or to end beside it
    /// when a person drags the button to the bottom right corner, keeping its own margin as the gap. Off, or when the page goes, the bar
    /// takes its whole width again. Where no tab bar holds the page, as in the iPad's split view, or where the button sits clear of the
    /// tabs, as on an iPhone on its side, nothing moves. The button is up only once the picker has shown, which can be after Draw turns on,
    /// so each time the canvas says the picker has shown (`PenButtonRoomView.toolsShown`) it looks for the button again.
    func tabBarBesidePenButton(_ on: Bool) -> some View {
        background(PenButtonRoom(on: on).accessibilityHidden(true))
    }
}

private struct PenButtonRoom: UIViewRepresentable {
    var on: Bool
    func makeUIView(context: Context) -> PenButtonRoomView { PenButtonRoomView() }
    func updateUIView(_ view: PenButtonRoomView, context: Context) { view.on = on }
    static func dismantleUIView(_ view: PenButtonRoomView, coordinator: ()) {
        view.on = false
        view.stopWatching()
        view.restore()
    }
}

/// Fills the song page behind everything, so it hears the page's size change and leaving the window (another tab, or Back).
final class PenButtonRoomView: UIView {
    /// Apple gives the pen button this accessibility identifier; the UI tests find the drawing tools by it too. PencilKit has no frame for
    /// a picker a person can move: `frameObscured(in:)` answers none.
    static let penButton = "Drawing-Palette"
    /// Posted by the ink canvas, with its window as the object, each time Apple's tool picker shows there or changes what it covers.
    static let toolsShown = Notification.Name("PraiseLineup.toolsShown")

    var on = false { didSet { if on != oldValue { later() } } }
    /// The bar, watched while Draw is on: UIKit lays it out afresh when the phone turns, which gives it back its whole width.
    private weak var bar: UITabBar?
    private var barMoves: [NSKeyValueObservation] = []
    /// The frame the tab bar controller gave the bar, where its tabs sit in that frame, and the narrower frame set here, so the bar goes back
    /// only while it still has the narrower one: a frame UIKit has laid out since is its own.
    private var given: CGRect?
    private var givenTabs: CGRect?
    private var narrowed: CGRect?
    /// A person can drag the pen button to the other bottom corner, and PencilKit says nothing of it, so its layer tells when it moves.
    private weak var pen: UIView?
    private var penMoves: [NSKeyValueObservation] = []
    private var moves = 0
    private var pending = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        NotificationCenter.default.addObserver(self, selector: #selector(pickerShown(_:)), name: Self.toolsShown, object: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        if on { later() }
    }

    @objc private func pickerShown(_ note: Notification) {
        if on, let window, note.object as? UIWindow === window { later() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        later()
    }

    /// After the update, layout or move that asked: the pen button and the tab bar have their frames for it by then. Asks made before
    /// that run once.
    private func later() {
        guard !pending else { return }
        pending = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            pending = false
            if on, window != nil {
                narrow()
            } else {
                stopWatching()
                restore()
            }
        }
    }

    /// A drag moves the pen button on every frame, and its tools open out with a move too: the bar steps aside once the button rests.
    private func penMoved() {
        moves += 1
        let move = moves
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self, moves == move else { return }
            later()
        }
    }

    private func narrow() {
        guard let tabs = holdingTabs, !tabs.isTabBarHidden, let container = tabs.tabBar.superview, let scene = window?.windowScene else { return }
        let bar = tabs.tabBar
        watch(bar)
        if !Self.same(bar.frame, narrowed) {
            given = bar.frame
            givenTabs = Self.tabs(of: bar, in: container)
            narrowed = nil
        }
        guard let given, let givenTabs, let button = penButton(in: scene) else { return restore() }
        let screen = scene.screen.coordinateSpace
        let pen = container.convert(button.convert(button.bounds, to: screen), from: screen)  // the button has a window of its own
        guard pen.intersects(givenTabs) else { return restore() }
        // Only a button at an end of the bar is stepped around: the tools open out to a strip across it, and a button held mid-drag can sit
        // over its middle, and the bar stays as it was for both.
        var room = given
        let end = given.width / 4
        if pen.midX < given.minX + end {
            room.origin.x = pen.maxX
            room.size.width = given.maxX - pen.maxX
        } else if pen.midX > given.maxX - end {
            room.size.width = pen.minX - given.minX
        } else {
            return
        }
        if !Self.same(bar.frame, room) { bar.frame = room }
        narrowed = room
    }

    func restore() {
        if let bar, let given, Self.same(bar.frame, narrowed) { bar.frame = given }
        given = nil
        givenTabs = nil
        narrowed = nil
    }

    func stopWatching() {
        barMoves = []
        penMoves = []
        pen = nil
    }

    private func watch(_ bar: UITabBar) {
        guard self.bar !== bar || barMoves.isEmpty else { return }
        self.bar = bar
        let laidOut: (CALayer, Any) -> Void = { [weak self] _, _ in MainActor.assumeIsolated { self?.later() } }
        barMoves = [bar.layer.observe(\.position) { laidOut($0, $1) }, bar.layer.observe(\.bounds) { laidOut($0, $1) }]
    }

    /// The pen button while it shows, watched for moves from when it is first found.
    private func penButton(in scene: UIWindowScene) -> UIView? {
        if let pen, pen.window != nil, Self.shows(pen) { return pen }
        guard let found = scene.windows.lazy.compactMap({ Self.find(in: $0) }).first else { return nil }
        pen = found
        let moved: (CALayer, Any) -> Void = { [weak self] _, _ in MainActor.assumeIsolated { self?.penMoved() } }
        penMoves = [
            found.layer.observe(\.position) { moved($0, $1) }, found.layer.observe(\.bounds) { moved($0, $1) },
            found.layer.observe(\.transform) { moved($0, $1) },
        ]
        return found
    }

    /// Where the bar's tabs sit, the buttons inside it: the bar is wider than its tabs, which on an iPhone on its side gather in its middle.
    /// The whole bar where none is found.
    private static func tabs(of bar: UITabBar, in container: UIView) -> CGRect {
        bar.layoutIfNeeded()
        var tabs = CGRect.null
        func look(in view: UIView) {
            for sub in view.subviews where !sub.isHidden && sub.alpha > 0 {
                if sub is UIControl { tabs = tabs.union(sub.convert(sub.bounds, to: container)) } else { look(in: sub) }
            }
        }
        look(in: bar)
        return tabs.isNull ? bar.frame : tabs
    }

    /// UIKit keeps a frame to the screen's pixels, so the one read back can differ from the one set by a fraction of a point.
    private static func same(_ frame: CGRect, _ other: CGRect?) -> Bool {
        guard let other else { return false }
        return abs(frame.minX - other.minX) < 1 && abs(frame.minY - other.minY) < 1 && abs(frame.width - other.width) < 1
            && abs(frame.height - other.height) < 1
    }

    private static func shows(_ view: UIView) -> Bool {
        var next: UIView? = view
        while let view = next {
            if view.isHidden || view.alpha == 0 { return false }
            next = view.superview
        }
        return true
    }

    private static func find(in view: UIView) -> UIView? {
        if view.isHidden || view.alpha == 0 { return nil }
        if view.accessibilityIdentifier == penButton { return view }
        for sub in view.subviews { if let found = find(in: sub) { return found } }
        return nil
    }

    /// The tab bar controller holding the page: the nearest view controller up the responder chain knows it.
    private var holdingTabs: UITabBarController? {
        var next: UIResponder? = self
        while let responder = next {
            if let controller = responder as? UIViewController { return controller.tabBarController }
            next = responder.next
        }
        return nil
    }
}
