import Domain
import PencilKit
import SwiftUI

extension View {
    /// Ink over a chart that reports its pieces' frames (PLChordChart with reportsInkFrames): what this person drew in this key, capo and view,
    /// drawn beside the words it was drawn by, over any drawing a leader shared with the team in the same view, which only shows.
    /// `draws` is the Draw button: with it off only Apple Pencil draws, with it on a finger does too.
    /// `editable` false only shows the ink (stage mode, where touches turn the page). `shown` false hides it (the Show notes switch is off).
    /// `fingerPassesAbove`: while Draw is on, a finger touch that starts this far from the layer's top goes to the view beneath, such as the
    /// song header's badges, instead of drawing; Apple Pencil still draws there and ink already drawn there still shows.
    /// `paletteFloats` hears, each time Apple's tool picker shows, whether it floats over the page where a person can move it (an iPad's
    /// palette, an iPhone's pen button) rather than docking along an edge.
    func inkLayer(
        songID: String, key: String, capo: Int, lyricsOnly: Bool, unit: CGFloat, draws: Bool, editable: Bool = true, shown: Bool = true,
        fingerPassesAbove: CGFloat = 0, paletteFloats: ((Bool) -> Void)? = nil
    ) -> some View {
        overlayPreferenceValue(InkFramesKey.self) { chart in
            if shown {
                GeometryReader { geo in
                    InkOverlay(
                        songID: songID, key: key, capo: capo, lyricsOnly: lyricsOnly, unit: unit, frames: chart.pieces(in: geo), words: chart.words(in: geo),
                        draws: draws, editable: editable,
                        fingerPassesAbove: fingerPassesAbove, paletteFloats: paletteFloats)
                }
            }
        }
    }
}

private struct InkOverlay: View {
    let songID: String, key: String, capo: Int, lyricsOnly: Bool
    let unit: CGFloat
    let frames: InkFrames
    let words: InkWords
    let draws: Bool
    let editable: Bool
    let fingerPassesAbove: CGFloat
    let paletteFloats: ((Bool) -> Void)?
    @Environment(Store.self) private var store

    var body: some View {
        let groups = store.ink(songID, key: key, capo: capo, lyricsOnly: lyricsOnly)?.groups ?? []
        let shared = store.sharedInk(songID, key: key, capo: capo, lyricsOnly: lyricsOnly)
        ZStack {
            if !shared.isEmpty {
                // Teammates' drawings sit under this person's own, and nothing drawn here can change them.
                let theirs = shared.flatMap(\.groups)
                let names = ListFormatter.localizedString(byJoining: shared.map(\.authorFirstName))
                InkCanvas(
                    groups: theirs, frames: frames, words: words, unit: unit, editable: false, fingerDraws: false,
                    identifier: "song-ink-shared", label: String(localized: "\(names)'s drawing")
                ) { _ in theirs }
            }
            InkCanvas(
                groups: groups, frames: frames, words: words, unit: unit, editable: editable, fingerDraws: draws, fingerPassesAbove: fingerPassesAbove
            ) { drawn in
                let merged = InkMath.merge(groups, drawn: drawn, frames: frames)
                store.drawInk(merged, for: songID, key: key, capo: capo, lyricsOnly: lyricsOnly)
                return merged
            }
            .stepping(
                InkStepping(
                    canUndo: { store.canUndoInk(songID, key: key, capo: capo, lyricsOnly: lyricsOnly) },
                    canRedo: { store.canRedoInk(songID, key: key, capo: capo, lyricsOnly: lyricsOnly) },
                    undo: { store.undoInk(for: songID, key: key, capo: capo, lyricsOnly: lyricsOnly) },
                    redo: { store.redoInk(for: songID, key: key, capo: capo, lyricsOnly: lyricsOnly) })
            )
            .palette(paletteFloats)
        }
    }
}

/// What Undo and Redo do for a canvas: the app's own steps (Domain InkSteps), so Apple's arrows on an iPad do what the top bar's buttons do.
struct InkStepping {
    var canUndo: () -> Bool
    var canRedo: () -> Bool
    var undo: () -> Bool
    var redo: () -> Bool
}

/// The undo manager a drawing canvas hands to Apple's tools: PencilKit's own steps are forgotten whenever the chart is laid out again, so
/// the tools' arrows run the app's steps instead, and what PencilKit registers is dropped.
@MainActor final class InkUndoManager: UndoManager {
    var stepping: InkStepping?
    override var canUndo: Bool { stepping?.canUndo() ?? false }
    override var canRedo: Bool { stepping?.canRedo() ?? false }
    override func undo() { _ = stepping?.undo() }
    override func redo() { _ = stepping?.redo() }
    override func registerUndo(withTarget target: Any, selector: Selector, object: Any?) {}
}

/// A PencilKit canvas that lets a finger through to the chart (a chord's diagram, scrolling) unless the Draw button is on.
final class InkCanvasUIView: PKCanvasView {
    var fingerDraws = false
    var editable = true
    /// While a finger draws, a finger touch that starts above this line goes to the view beneath (the song header's badges).
    var fingerPassesAbove: CGFloat = 0
    /// How VoiceOver and tests name this canvas: `song-ink`, "Your drawing" for this person's own; `song-ink-shared` and the author for a teammate's.
    var identifier = "song-ink"
    var label = String(localized: "Your drawing")
    /// Set on this person's own canvas: Undo and Redo run the app's steps. A teammate's shared canvas keeps PencilKit's own.
    let steps = InkUndoManager()
    private var usesSteps = false
    func useSteps(_ stepping: InkStepping?) {
        steps.stepping = stepping
        usesSteps = stepping != nil
    }
    override var undoManager: UndoManager? { usesSteps ? steps : super.undoManager }

    /// VoiceOver and tests can tell there is a drawing on the chart.
    func describeInk() {
        let count = drawing.strokes.count
        isAccessibilityElement = count > 0
        accessibilityIdentifier = count > 0 ? identifier : nil
        accessibilityLabel = count > 0 ? label : nil
        accessibilityValue = count == 0 ? nil : String(localized: "\(count) strokes")
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard editable else { return nil }
        let pencil = event?.allTouches?.contains(where: { $0.type == .pencil }) == true
        if fingerDraws { return point.y < fingerPassesAbove && !pencil ? nil : super.hitTest(point, with: event) }
        guard pencil else { return nil }
        return super.hitTest(point, with: event)
    }
}

struct InkCanvas: UIViewRepresentable {
    /// A launch from an empty store starts the tool picker on the pen; set once at start-up (`AppDependencies`).
    nonisolated(unsafe) static var startsOnPen = false

    var groups: [InkGroup]
    var frames: InkFrames
    var words: InkWords
    var unit: CGFloat
    var editable: Bool
    var fingerDraws: Bool
    var fingerPassesAbove: CGFloat = 0
    var identifier = "song-ink"
    var label = String(localized: "Your drawing")
    /// Called with the groups the canvas drew; returns the groups the store now keeps.
    var onChange: ([InkGroup]) -> [InkGroup]
    var stepping: InkStepping?
    /// Told whether Apple's tool picker floats each time it shows on this canvas (see `Coordinator.tellPalette`).
    var paletteFloats: ((Bool) -> Void)?

    func stepping(_ stepping: InkStepping) -> InkCanvas {
        var c = self
        c.stepping = stepping
        return c
    }
    func palette(_ floats: ((Bool) -> Void)?) -> InkCanvas {
        var c = self
        c.paletteFloats = floats
        return c
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> InkCanvasUIView {
        let canvas = InkCanvasUIView()
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.isScrollEnabled = false
        canvas.tool = PKInkingTool(.pen, color: .label, width: 3)
        canvas.delegate = context.coordinator
        context.coordinator.canvas = canvas
        return canvas
    }

    func updateUIView(_ canvas: InkCanvasUIView, context: Context) {
        let c = context.coordinator
        c.parent = self
        canvas.editable = editable
        canvas.useSteps(stepping)
        canvas.fingerDraws = fingerDraws
        canvas.fingerPassesAbove = fingerPassesAbove
        canvas.identifier = identifier
        canvas.label = label
        canvas.drawingPolicy = fingerDraws ? .anyInput : .pencilOnly
        // The ink is drawn again when the chart is laid out differently or the ink changed somewhere else; ink this canvas drew itself is already on it.
        if c.shownFrames != frames || c.shownWords != words || c.shownUnit != unit || c.emitted != groups {
            c.shownFrames = frames
            c.shownWords = words
            c.shownUnit = unit
            c.emitted = groups
            let drawing = InkMath.compose(groups, frames: frames, words: words, unit: unit)
            c.assigned = drawing.dataRepresentation()
            canvas.drawing = drawing
        }
        canvas.describeInk()
        c.setPicker(visible: fingerDraws && editable)
    }

    @MainActor final class Coordinator: NSObject, PKCanvasViewDelegate, PKToolPickerObserver {
        var parent: InkCanvas?
        weak var canvas: InkCanvasUIView?
        var shownFrames: InkFrames = [:]
        var shownWords = InkWords()
        var shownUnit: CGFloat = 0
        var emitted: [InkGroup] = []
        var assigned = Data()
        private let picker: PKToolPicker = {
            let picker = PKToolPicker()
            // Apple's picker keeps the tool last picked in the app's settings, which a launch from an empty store (a data root, the UI
            // tests) does not clear; such a launch starts on the pen, so a lasso left from an earlier run does not select where a test draws.
            if InkCanvas.startsOnPen { picker.selectedToolItem = PKToolPickerInkingItem(type: .pen) }
            return picker
        }()
        private var pickerVisible = false
        private var observesPicker = false
        private var toldFloats: Bool?

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            guard let parent else { return }
            let data = canvasView.drawing.dataRepresentation()
            guard data != assigned else { return }
            assigned = data
            let drawn = InkMath.groups(of: canvasView.drawing, frames: parent.frames, words: parent.words, unit: parent.unit)
            emitted = parent.onChange(drawn)
            self.canvas?.describeInk()
        }

        /// Apple's tool picker (pen, marker, eraser, lasso, colours; on an iPad its arrows run the app's Undo and Redo) shows while Draw is on.
        func setPicker(visible: Bool) {
            guard let canvas, visible != pickerVisible else { return }
            pickerVisible = visible
            if visible {
                if !observesPicker {
                    picker.addObserver(self)
                    observesPicker = true
                }
                picker.addObserver(canvas)
                picker.setVisible(true, forFirstResponder: canvas)
                DispatchQueue.main.async { canvas.becomeFirstResponder() }
            } else {
                picker.setVisible(false, forFirstResponder: canvas)
                picker.removeObserver(canvas)
                canvas.resignFirstResponder()
            }
        }

        func toolPickerVisibilityDidChange(_ toolPicker: PKToolPicker) { tellPalette(toolPicker) }
        func toolPickerFramesObscuredDidChange(_ toolPicker: PKToolPicker) { tellPalette(toolPicker) }

        /// A tool picker a person can move (an iPad's floating palette, an iPhone's pen button, at the bottom unless they drag it) floats. It
        /// obscures no frame when it first shows, as Apple's header for `frameObscured(in:)` puts it, but shown again for another canvas (a
        /// paged chart makes its pages again when the device turns) it names its own frame. One docked along an edge names the frame it
        /// covers, which reaches across the window or down it. Told only while it shows, only when the answer changes, and after the update
        /// that showed it, so the page's own state does not change during a view update. The tab bar is told each time it shows, or what it
        /// covers changes, through `PenButtonRoomView.toolsShown`, so it looks for the pen button again without a change to the page's state.
        private func tellPalette(_ toolPicker: PKToolPicker) {
            guard toolPicker.isVisible, let window = canvas?.window else { return }
            DispatchQueue.main.async { NotificationCenter.default.post(name: PenButtonRoomView.toolsShown, object: window) }
            guard let tell = parent?.paletteFloats else { return }
            let covered = toolPicker.frameObscured(in: window)
            let docked = !covered.isNull && (covered.width >= window.bounds.width - 1 || covered.height >= window.bounds.height - 1)
            let floats = !docked
            guard floats != toldFloats else { return }
            toldFloats = floats
            Task { tell(floats) }
        }
    }
}
