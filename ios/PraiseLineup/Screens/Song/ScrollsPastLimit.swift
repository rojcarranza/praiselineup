import SwiftUI

struct ScrollsPastLimit: ViewModifier {
    var limit: CGFloat
    var endMargin: CGFloat
    var onScroll: () -> Void
    /// The view's own height, read in either form: a vertical scroll view lets its content take its own height too.
    @State private var height: CGFloat = 0
    /// The edges of the scrolling area that have more of the view past them.
    @State private var cut: Edge.Set = []
    /// How far past the scrolling area's sides a control's shadow still shows: the drum strip's raised shadow is 20 points soft.
    private static let shadowReach: CGFloat = 40

    func body(content: Content) -> some View {
        let measured = content.onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { height = $0 })
        if limit > 0, height + endMargin > limit + 1 {
            ScrollView { measured }
                // The scroll view's own clip cut the drum strip's shadow off at its sides and bottom, drawing a pale box around the strip.
                .scrollClipDisabled()
                .frame(height: limit - endMargin)
                // Cut where rows scroll out of sight, at the top and bottom only. The sides stay open, and at the end the margin under the
                // area fades out, so a shadow ends softly there.
                .mask {
                    VStack(spacing: 0) {
                        Rectangle()
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: endMargin)
                            .opacity(cut.contains(.bottom) ? 0 : 1)
                    }
                    .padding(.bottom, -endMargin)
                    .padding(.horizontal, -Self.shadowReach)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicatorsFlash(onAppear: true)
                .onScrollGeometryChange(
                    for: Edge.Set.self,
                    of: { geometry in
                        var cut: Edge.Set = []
                        if geometry.visibleRect.minY > 1 { cut.insert(.top) }
                        if geometry.visibleRect.maxY < geometry.contentSize.height - 1 { cut.insert(.bottom) }
                        return cut
                    }
                ) { _, now in cut = now }
                .onScrollPhaseChange { _, _ in onScroll() }
                // A row the edge cuts through fades into the page, so it reads as more to scroll to; cut sharp, the strip's
                // half rows read as a drawing fault, and a chart line just past the edge ran into them.
                .overlay(alignment: .top) { fade(.top) }
                .overlay(alignment: .bottom) { fade(.bottom) }
                // The margin sits under the scrolling area, not in it. A scroll view whose edge meets the tab bar's reaches on under the
                // tab bar: there a control scrolled out of sight took a tap meant for the chart beside the tab bar, and drew its glass.
                .padding(.bottom, endMargin)
        } else {
            measured.padding(.bottom, endMargin)
        }
    }

    private func fade(_ edge: Edge) -> some View {
        LinearGradient(
            colors: [PLColor.surfaceCard, PLColor.surfaceCard.opacity(0)],
            startPoint: edge == .top ? .top : .bottom, endPoint: edge == .top ? .bottom : .top
        )
        .frame(height: 24)
        // As wide as the shadows reach: stopping at the area's sides, it cut a hard notch into a tempo panel's shadow.
        .padding(.horizontal, -Self.shadowReach)
        .opacity(cut.contains(Edge.Set(edge)) ? 1 : 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
