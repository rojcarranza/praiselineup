import SwiftUI
import UIKit

/// A tap on Paste or a section chip, which the chart box answers by showing where the text went.
struct SongEditorChartReveal: Equatable {
    private(set) var count = 0
    /// Where the caret goes, as a UTF-16 offset into the chart; nil keeps the chart's start in view, as after a paste into an empty box.
    private(set) var caret: Int?

    mutating func ask(caret: Int?) {
        count += 1
        self.caret = caret
    }
}

/// The chart's text in a text view that scrolls itself: a long chart lays out only near the lines it shows. `TextEditor` at a fixed height
/// cannot do what this does: bring an added section into view with the keyboard down, or keep the typed line above the keyboard when the
/// box stands partly behind it (an iPad on its side, the largest text sizes).
struct SongEditorChartTextView: UIViewRepresentable {
    let text: Binding<String>
    let shown: String
    let reveal: SongEditorChartReveal
    /// What the box adds above and below this view, inside its border: the page is moved by the bordered box, so `SongEditorChartField` pads
    /// by this.
    static let boxPadding: CGFloat = 8
    /// The room kept between the box's border and the keyboard or the top bar.
    private static let clearance: CGFloat = 8

    func makeCoordinator() -> Coordinator { Coordinator(text: text, shown: shown, reveals: reveal.count) }

    func makeUIView(context: Context) -> UITextView {
        // TextKit 1, for `layoutManager`: `show(_:in:)` needs true line positions far from what is drawn.
        let view = UITextView(usingTextLayoutManager: false)
        let token = PLText.mono.token
        let face = UIFont(name: PLFont.faceName(family: token.family, weight: token.weight), size: token.size)
        view.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: face ?? .monospacedSystemFont(ofSize: token.size, weight: .medium))
        view.adjustsFontForContentSizeCategory = true
        view.textColor = PLColor.uiColor("text-primary")
        view.tintColor = PLColor.uiColor("accent")
        view.backgroundColor = .clear
        view.autocorrectionType = .no
        view.autocapitalizationType = .none
        view.keyboardDismissMode = .interactive
        view.contentInsetAdjustmentBehavior = .never
        view.accessibilityLabel = String(localized: "Chart")
        view.accessibilityIdentifier = "chart-editor"
        view.text = shown
        view.delegate = context.coordinator
        context.coordinator.view = view
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let held = context.coordinator
        held.text = text
        let asked = held.reveals != reveal.count
        held.reveals = reveal.count
        if held.known != shown { held.take(shown, into: view, undoable: asked) }
        if asked { held.show(reveal, in: view) }
    }

    @MainActor final class Coordinator: NSObject, UITextViewDelegate {
        var text: Binding<String>
        /// The text the view and the editor last agreed on; a different `shown` is a change made outside the view.
        private(set) var known: String
        var reveals: Int
        weak var view: UITextView?
        /// Where the keyboard ended up on the screen; nil while it is away.
        private var keys: CGRect?
        private var taking = false
        private var showing = false

        init(text: Binding<String>, shown: String, reveals: Int) {
            self.text = text
            known = shown
            self.reveals = reveals
            super.init()
            for name in [UIResponder.keyboardDidShowNotification, UIResponder.keyboardDidHideNotification] {
                NotificationCenter.default.addObserver(self, selector: #selector(keyboardMoved), name: name, object: nil)
            }
        }

        @objc private func keyboardMoved(_ note: Notification) {
            keys = note.name == UIResponder.keyboardDidShowNotification ? note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect : nil
            if let view, view.isFirstResponder { showCaret(view) }
        }

        func textViewDidChange(_ view: UITextView) {
            guard !taking else { return }
            known = view.text
            text.wrappedValue = view.text
            showCaretSoon(view)
        }

        /// A caret moved with no typing (an arrow or Command key) moves the page too; a selection being dragged by its handle does not.
        func textViewDidChangeSelection(_ view: UITextView) {
            if !taking, view.isFirstResponder, view.selectedRange.length == 0 { showCaretSoon(view) }
        }

        /// One pass for a key, which reports both a new text and a new selection, and after the page scroll the system makes itself
        /// when the caret jumps.
        private func showCaretSoon(_ view: UITextView) {
            guard !showing else { return }
            showing = true
            DispatchQueue.main.async { [weak self, weak view] in
                self?.showing = false
                if let view { self?.showCaret(view) }
            }
        }

        /// Puts a change made outside the view into it. One the person asked for (`undoable`) replaces only what differs, through the text
        /// input, so Undo takes it out again; setting `text` would forget the typing that can be undone.
        func take(_ new: String, into view: UITextView, undoable: Bool) {
            taking = true
            defer { taking = false }
            known = new
            view.unmarkText()
            let caret = view.selectedRange.location
            let kept = view.text.commonPrefix(with: new, options: .literal)
            if undoable, let from = view.position(from: view.beginningOfDocument, offset: kept.utf16.count),
                let rest = view.textRange(from: from, to: view.endOfDocument)
            {
                view.replace(rest, withText: String(decoding: Array(new.utf16.dropFirst(kept.utf16.count)), as: UTF16.self))
            } else {
                view.text = new
                view.selectedRange = NSRange(location: min(caret, new.utf16.count), length: 0)
            }
        }

        func show(_ reveal: SongEditorChartReveal, in view: UITextView) {
            view.selectedRange = NSRange(location: min(reveal.caret ?? 0, view.text.utf16.count), length: 0)
            guard reveal.caret != nil else {
                view.contentOffset = .zero
                return
            }
            // Lines never drawn have guessed heights, which would scroll past the caret: laid out here, once, never on a key.
            view.layoutManager.ensureLayout(for: view.textContainer)
            showCaret(view)
        }

        /// Keeps the caret's line and the next one in the box, then moves the page so that the box's whole border shows between the top bar and
        /// the keyboard, or, where the box is taller than that room, as much of it as fits with those lines in it.
        private func showCaret(_ view: UITextView) {
            guard let caretAt = view.selectedTextRange?.end else { return }
            let line = view.caretRect(for: caretAt)
            let wantedSeen = CGRect(x: line.minX, y: line.minY - 10, width: line.width, height: line.height * 2 + 20)
            guard wantedSeen.origin.y.isFinite, view.bounds.height > 0 else { return }
            let top = view.contentOffset.y
            let room = view.bounds.height
            let text = view.layoutManager.usedRect(for: view.textContainer).height + view.textContainerInset.top + view.textContainerInset.bottom
            var wanted = top
            if wantedSeen.minY < top { wanted = wantedSeen.minY } else if wantedSeen.maxY > top + room { wanted = wantedSeen.maxY - room }
            wanted = min(max(wanted, 0), max(0, text - room))
            if wanted != top { view.setContentOffset(CGPoint(x: 0, y: wanted), animated: false) }
            // Only what the box shows of the line may move the page, never a place outside the box.
            let seen = wantedSeen.intersection(view.bounds)
            guard !seen.isNull else { return }
            var outer = view.superview
            while let above = outer, !(above is UIScrollView) { outer = above.superview }
            guard let page = outer as? UIScrollView else { return }
            let box = view.convert(view.bounds, to: page).insetBy(dx: 0, dy: -SongEditorChartTextView.boxPadding)
            let lines = view.convert(seen, to: page)
            var free = page.bounds.inset(by: page.adjustedContentInset)
            // The page's bottom inset still changes after the last keyboard notification, as when an iPad folds its keys away and brings them
            // back, and nothing would move the page again then. A floating keyboard, which ends above the screen's bottom, takes no room.
            if let keys, let screen = page.window?.screen, keys.maxY >= screen.bounds.maxY {
                free.size.height = page.convert(keys, from: screen.coordinateSpace).minY - free.minY
            }
            // Less room than a control is a page caught mid-change: moving by that sends it anywhere.
            guard free.height >= 44 else { return }
            let spare = free.height - box.height
            // Room for the border but not for all of the clearance is shared between the two ends.
            var part = box.insetBy(dx: 0, dy: -min(SongEditorChartTextView.clearance, max(spare, 0) / 2))
            if spare < 0 {
                // The screenful of the box nearest to where the page stands that holds the lines.
                part.size.height = free.height
                part.origin.y = min(max(free.minY, box.minY, lines.maxY - free.height), box.maxY - free.height, lines.minY)
            }
            let move = part.minY < free.minY ? part.minY - free.minY : max(0, part.maxY - free.maxY)
            // `scrollRectToVisible` would go by the insets.
            if move != 0 { page.contentOffset.y += move }
        }
    }
}
