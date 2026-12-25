import Domain
import SwiftUI

/// The controls on the song page, around the chart: the Listen strip and the dock (or a drummer's tempo panel, or Edit chart's bar) under it,
/// and over it the practice loop's offer and the click's bar. Owns the heights it measures to keep them within the page.
struct SongControlsLayer: ViewModifier {
    let song: Song
    let prefs: SongPrefs
    let click: SongClick
    let wide: Bool
    @Binding var currentID: String
    @Binding var sheet: SongSheet?

    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The chart's height, the room the click's bar and the loop's controls have over it.
    @State private var chartHeight: CGFloat = 0
    /// The room between the top bar and the tab bar: the chart's area and the controls under it together.
    @State private var pageHeight: CGFloat = 0
    /// The folded drum strip's height, where the drummer's full panel opens from while Draw puts the controls on top.
    @State private var drumStripHeight: CGFloat = 0
    /// The controls' height on the page, their bottom margin included.
    @State private var controlsHeight: CGFloat = 0
    /// The practice loop's offer or panel's height over the chart, 0 while neither shows.
    @State private var loopControlsHeight: CGFloat = 0

    /// The most of the page, between the top bar and the tab bar, the controls under the chart take; past it they scroll in their own
    /// area. At accessibility text sizes on a small iPhone or an iPhone turned sideways, the Listen strip and the dock otherwise filled
    /// the page, and no line of the chart could be scrolled into view (PLS-827).
    private static let controlsShare: CGFloat = 2.0 / 3

    private var model: SongPageModel { click.model }
    private var onTop: Bool { model.controlsOnTop }

    /// The drummer's full panel's room, its margin included: from the drum strip's chart-side edge to the page's far edge. Under the chart
    /// it stops 8 points short of the top bar, so its scrolling area never meets the top bar's edge and reaches on under it.
    private var drumPanelRoom: CGFloat { onTop ? pageHeight - (controlsHeight - drumStripHeight - 8) : pageHeight - 8 }

    /// The click's bar's room over the chart: the chart's height less the practice loop's controls and 8 points at each end, so the bar
    /// stops short of the top bar as a drummer's panel does. At the largest text sizes on an iPhone turned sideways the bar, its words whole,
    /// is taller than the chart, and its play button and tempo went off the top of the screen.
    private var clickBarRoom: CGFloat { chartHeight - 16 - (loopControlsHeight > 0 ? loopControlsHeight + 8 : 0) }

    /// The bar slides out of the way toward the dock's edge (down, or up while the dock is under the top bar), or fades where the person asked for less motion.
    private var barTransition: AnyTransition { reduceMotion ? .opacity : .move(edge: onTop ? .top : .bottom).combined(with: .opacity) }

    func body(content: Content) -> some View {
        let drums = click.settings.drums
        let floats = click.clicking && !voiceOver
        let bpm = Binding<Int>(get: { prefs.practiceBpm ?? song.bpm }, set: { click.setPractice($0, song: song) })
        content
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { chartHeight = $0 }
            // The click's bar floats over the chart, so the chart keeps its fit and its text size while the bar comes and goes. It sits on the dock's side.
            .overlay(alignment: onTop ? .top : .bottom) {
                VStack(spacing: 8) {
                    // The practice loop (PLS-751) sits on the chart's side of the click's bar; past half the chart's height it scrolls, so
                    // at the largest text sizes its close button and Again stay in reach.
                    if !onTop { loopControls }
                    if !drums && floats && model.barShown {
                        SongMetronomeBar(song: song, prefs: prefs, click: click, bpm: bpm, sheet: $sheet)
                            .simultaneousGesture(TapGesture().onEnded { model.touchBar() })
                            // A drag that scrolls the bar is a touch on it too, so the bar does not fold under the finger.
                            .scrollsPast(clickBarRoom, endMargin: 0) { model.touchBar() }
                            .controlsWidth(wide: wide)
                            .transition(barTransition)
                    }
                    if onTop { loopControls }
                }
                .padding(.bottom, onTop ? 0 : 8)
                .animation(reduceMotion ? nil : PLMotion.easeOut, value: model.practiceLoop.state)
            }
            .background(PLColor.surfaceCard)
            // On an iPhone the pen button the tools fold into floats over the tab bar's first tab, Sunday, so the bar starts beside it while Draw is on.
            .tabBarBesidePenButton(onTop)
            // The inset keeps one height on either edge, so the chart's measured area, which feeds the fit, does not change when Draw moves the controls.
            .safeAreaInset(edge: onTop ? .top : .bottom, spacing: 0) {
                controls(drums: drums, floats: floats, bpm: bpm)
                    .scrollsPast(pageHeight * Self.controlsShare, endMargin: 8)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { controlsHeight = $0 }
                    // Outside the controls' scrolling area, so a drummer's full panel opens whole over the chart when the controls scroll.
                    .overlay(alignment: .bottom) { drumPanelOverCharts(drums: drums, floats: floats, bpm: bpm) }
            }
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { pageHeight = $0 }
            // Nothing here takes typing. On an iPad rotated after launch, UIKit can report a keyboard that is not there, which would lift the dock and shrink the chart.
            .ignoresSafeArea(.keyboard)
            .task(id: model.barTouch) { await click.hideBarLater() }
            .task(id: model.loopOfferTouch) { await click.expireLoopOffer() }
            .onChange(of: voiceOver) { _, on in
                if on { model.barShown = true }
                model.touchBar()
            }
    }

    private var loopControls: some View {
        SongLoopControls(song: song, prefs: prefs, click: click, transition: barTransition, sheet: $sheet)
            .scrollsPast(chartHeight / 2, endMargin: 8).controlsWidth(wide: wide)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { loopControlsHeight = $0 })
    }

    /// Under the chart: Edit chart's bar while editing; otherwise the Listen strip and the dock, or a drummer's tempo panel. Over it while
    /// Draw is on where the tool picker floats.
    @ViewBuilder private func controls(drums: Bool, floats: Bool, bpm: Binding<Int>) -> some View {
        VStack(spacing: 8) {
            if let edit = model.edit {
                SongEditBar(song: song, edit: edit, click: click)
            } else {
                // A drummer's full panel opens upward over the strip but does not always cover it: at large text sizes the strip's top
                // showed above the panel, cut through its title. So the strip goes out of sight with the folded drum strip while the panel
                // is open; with the controls on top the panel opens downward from the folded strip and leaves the Listen strip in sight.
                let stripCovered = drums && floats && model.barShown && !onTop
                ListenStrip(
                    song: song, chartKey: song.chartKey(prefs),
                    onOpenListen: { sheet = .listen($0, changing: $1) },
                    onPlayInOriginal: {
                        if let original = song.originalKey { click.store.update(song.id) { $0.choose(original, on: song) } }
                    }, parts: model.parts
                )
                .opacity(stripCovered ? 0 : 1).accessibilityHidden(stripCovered)
                if drums && floats {
                    // While the click plays the chart fits above the strip, and the full panel opens over the chart in the strip's place.
                    SongDrumStrip(song: song, prefs: prefs, click: click)
                        .opacity(model.barShown ? 0 : 1).accessibilityHidden(model.barShown)
                        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { drumStripHeight = $0 }
                } else if drums {
                    SongDrumPanel(song: song, prefs: prefs, click: click, bpm: bpm, currentID: $currentID, sheet: $sheet)
                } else {
                    if click.clicking && !floats { SongMetronomeBar(song: song, prefs: prefs, click: click, bpm: bpm, sheet: $sheet) }
                    SongDock(song: song, prefs: prefs, click: click, sheet: $sheet)
                }
            }
        }
        .controlsWidth(wide: wide)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func drumPanelOverCharts(drums: Bool, floats: Bool, bpm: Binding<Int>) -> some View {
        if model.edit == nil, drums, floats, model.barShown {
            SongDrumPanel(song: song, prefs: prefs, click: click, bpm: bpm, currentID: $currentID, sheet: $sheet)
                .simultaneousGesture(TapGesture().onEnded { model.touchBar() })
                .fixedSize(horizontal: false, vertical: true)
                .controlsWidth(wide: wide)
                // Taller than its room (an iPhone turned sideways at the largest text sizes), the panel's first row opened off the
                // top of the screen; past its room it scrolls instead, ending softly 8 points short of the page's edge.
                // A drag that scrolls the panel is a touch on it too: the panel folded under the finger 3 s after it opened.
                .scrollsPast(drumPanelRoom, endMargin: 8) { model.touchBar() }
                // The drum strip is the last of the controls, 8 points above the inset's bottom, where the panel's own 8-point margin
                // puts the panel's bottom: it opens from the strip's chart-side edge, upward over the chart under the chart, downward
                // over it while Draw puts the controls on top.
                .alignmentGuide(.bottom) { d in onTop ? d[.top] + drumStripHeight + 8 : d[.bottom] }
                .transition(barTransition)
        }
    }
}

extension View {
    /// The width of the dock and what goes with it (the Listen strip, the click's bar, a drummer's panel, Edit chart's bar): the song's
    /// column less 12 points each side, and on an iPad at most 500 points. An iPad's column can be narrower than 524 points, as upright
    /// with the Library beside the song (461 on an iPad Pro 11), where without the margin the dock touched both of its edges.
    func controlsWidth(wide: Bool) -> some View {
        frame(maxWidth: wide ? 500 : .infinity).padding(.horizontal, 12)
    }

    /// Shows the view at its own height while that is at most `limit`, and in a scrolling area `limit` tall, starting at its top, once
    /// it is taller. Below the limit it is not in a scroll view at all, so the controls keep the layout they had before the limit, with
    /// nothing clipped and no scroll view taking their drags. `endMargin` is the empty space under the view, where its shadows fall.
    /// `onScroll` runs as a scroll starts, moves on its own or stops.
    func scrollsPast(_ limit: CGFloat, endMargin: CGFloat, onScroll: @escaping () -> Void = {}) -> some View {
        modifier(ScrollsPastLimit(limit: limit, endMargin: endMargin, onScroll: onScroll))
    }
}
