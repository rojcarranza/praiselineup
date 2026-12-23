import SwiftUI
import UIKit

/// Reads where a paged chart's page dots stand, from the dots themselves: the distance from the bottom of the view it is the background of to
/// the top of the dots. The fit keeps its pages above that line, so a line never runs on under the dots (#1047). It reports nothing while the
/// view holds no page control.
struct PageDotsProbe: UIViewRepresentable {
    var onInset: (CGFloat) -> Void

    func makeUIView(context: Context) -> Probe { Probe() }

    func updateUIView(_ view: Probe, context: Context) { view.onInset = onInset }

    final class Probe: UIView {
        var onInset: (CGFloat) -> Void = { _ in }

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        override func layoutSubviews() {
            super.layoutSubviews()
            // The dots are laid out with the pages, a frame after this view.
            DispatchQueue.main.async { [weak self] in self?.measure() }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            DispatchQueue.main.async { [weak self] in self?.measure() }
        }

        private func measure() {
            guard let window, bounds.height > 0, let dots = Self.pageControl(in: window, within: window.convert(bounds, from: self)) else { return }
            let frame = convert(dots.bounds, from: dots)
            onInset(max(bounds.maxY - frame.minY, 0))
        }

        /// The page control whose frame lies in `area`, in window space.
        private static func pageControl(in root: UIView, within area: CGRect) -> UIPageControl? {
            if let control = root as? UIPageControl, !control.isHidden, area.intersects(control.convert(control.bounds, to: nil)) { return control }
            for child in root.subviews { if let found = pageControl(in: child, within: area) { return found } }
            return nil
        }
    }
}
