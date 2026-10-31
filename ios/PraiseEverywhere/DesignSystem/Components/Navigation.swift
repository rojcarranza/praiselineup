import SwiftUI

// MARK: Nav bar

/// A custom large-title header (eyebrow, Newsreader title, leading and trailing controls).
/// Screens inside the app's NavigationStack use the system bar styled by `PEAppearance`; this is for custom chrome.
struct PENavBar<Leading: View, Trailing: View>: View {
    let title: String
    var eyebrow: String?
    var large = true
    var backLabel: String?
    var onBack: (() -> Void)?
    @ViewBuilder var leading: () -> Leading
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: PESpace.s4) {
                HStack(spacing: PESpace.s4) {
                    if let onBack {
                        Button(action: onBack) {
                            HStack(spacing: 2) {
                                PEIcon(name: "chevron-left", size: 24, color: PEColor.accent)
                                if let backLabel { Text(backLabel).peText(.body, color: PEColor.accent) }
                            }
                            .frame(minHeight: PELayout.navBarHeight)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(backLabel.map { "Back to \($0)" } ?? "Back")
                    }
                    leading()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !large {
                    Text(title).peText(.headline).lineLimit(1).accessibilityAddTraits(.isHeader)
                }
                HStack(spacing: PESpace.s4) { trailing() }.frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, PESpace.s5)
            .frame(minHeight: PELayout.navBarHeight)
            if large {
                VStack(alignment: .leading, spacing: 2) {
                    if let eyebrow { Text(eyebrow).peText(.overline, color: PEColor.accent) }
                    Text(title).peText(.displayL).accessibilityAddTraits(.isHeader)
                }
                .padding(.horizontal, PELayout.screenMargin).padding(.top, 2).padding(.bottom, 10)
            }
        }
    }
}

extension PENavBar where Leading == EmptyView {
    init(title: String, eyebrow: String? = nil, large: Bool = true, backLabel: String? = nil, onBack: (() -> Void)? = nil,
         @ViewBuilder trailing: @escaping () -> Trailing) {
        self.init(title: title, eyebrow: eyebrow, large: large, backLabel: backLabel, onBack: onBack, leading: { EmptyView() }, trailing: trailing)
    }
}

extension PENavBar where Leading == EmptyView, Trailing == EmptyView {
    init(title: String, eyebrow: String? = nil, large: Bool = true, backLabel: String? = nil, onBack: (() -> Void)? = nil) {
        self.init(title: title, eyebrow: eyebrow, large: large, backLabel: backLabel, onBack: onBack, leading: { EmptyView() }, trailing: { EmptyView() })
    }
}

// MARK: Tab bar

struct PETabItem: Identifiable, Hashable {
    let id: String
    let label: String
    let icon: String
    var badge: Int = 0
}

/// The design's floating glass tab bar. The app shell uses the system tab bar (also glass on this OS) tinted from the same tokens.
struct PETabBar: View {
    let tabs: [PETabItem]
    @Binding var selection: String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(tabs) { t in
                let on = t.id == selection
                Button { selection = t.id } label: {
                    VStack(spacing: 3) {
                        PEIcon(name: t.icon, size: 23, color: on ? PEColor.accent : PEColor.textPrimary)
                        Text(t.label).font(PEFont.sans(600, 11, relativeTo: .caption)).foregroundStyle(on ? PEColor.accent : PEColor.textPrimary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background { if on { Capsule().fill(PEColor.accentSoft) } }
                    .overlay(alignment: .topTrailing) {
                        if t.badge > 0 {
                            Text("\(t.badge)").font(PEFont.sans(700, 10, relativeTo: .caption)).foregroundStyle(.white)
                                .padding(.horizontal, 4).frame(minWidth: 16, minHeight: 16)
                                .background(PEColor.danger, in: Capsule()).padding(.top, 5).padding(.trailing, 18)
                                .accessibilityLabel("\(t.badge) new")
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(4)
        .frame(minHeight: 62)
        .peGlass(in: Capsule())
        .peAnimation(PEMotion.easeOut, value: selection)
    }
}

// MARK: Sheet

/// Sheet content: title row with a close button, scrolling body and an optional footer.
/// Present it with `.peSheet` so the detent, corner radius and surface follow the design.
struct PESheetContent<Content: View, Footer: View>: View {
    let title: String
    var onClose: (() -> Void)?
    @ViewBuilder var content: () -> Content
    @ViewBuilder var footer: () -> Footer

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: PESpace.s4) {
                Text(title).peText(.title3).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                if let onClose { PEIconButton(icon: "x", variant: .secondary, size: 32, label: "Close", action: onClose) }
            }
            .padding(.leading, 20).padding(.trailing, PESpace.s5).padding(.top, PESpace.s8).padding(.bottom, PESpace.s4)
            ScrollView { content().padding(.horizontal, 20).padding(.top, PESpace.s2).padding(.bottom, PESpace.s4).frame(maxWidth: .infinity, alignment: .leading) }
            let f = footer()
            if Footer.self != EmptyView.self { f.padding(.horizontal, 20).padding(.top, PESpace.s4) }
        }
        .padding(.bottom, PESpace.s4)
        .background(PEColor.surfaceRaised)
    }
}

extension PESheetContent where Footer == EmptyView {
    init(title: String, onClose: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, onClose: onClose, content: content, footer: { EmptyView() })
    }
}

enum PESheetDetent { case auto, medium, large }

extension View {
    func peSheet<Sheet: View>(isPresented: Binding<Bool>, detent: PESheetDetent = .medium, takesTyping: Bool = false, @ViewBuilder content: @escaping () -> Sheet) -> some View {
        sheet(isPresented: isPresented) { content().peSheetPresentation(detent, takesTyping: takesTyping) }
    }

    func peSheet<Item: Identifiable, Sheet: View>(item: Binding<Item?>, detent: PESheetDetent = .medium, takesTyping: Bool = false, @ViewBuilder content: @escaping (Item) -> Sheet) -> some View {
        sheet(item: item) { content($0).peSheetPresentation(detent, takesTyping: takesTyping) }
    }

    /// A column's background, down to the bottom of the screen. As with a sheet, only a screen that takes typing leaves room for the keyboard;
    /// its background reaches past that room, so a keyboard that is not there (see below) leaves no band of another colour.
    func peScreenBackground(_ colour: Color = PEColor.bgApp, takesTyping: Bool = false) -> some View {
        background { colour.ignoresSafeArea() }
            .ignoresSafeArea(takesTyping ? [] : .keyboard)
    }

    /// Only a sheet that takes typing leaves room for the keyboard. On an iPad rotated after launch, once any keyboard has been up, UIKit
    /// goes on reporting one that is not there, and a sheet that made room for it would leave its body no height at all.
    fileprivate func peSheetPresentation(_ detent: PESheetDetent, takesTyping: Bool) -> some View {
        ignoresSafeArea(takesTyping ? [] : .keyboard)
            .presentationDetents(detent == .large ? [.large] : detent == .medium ? [.medium, .large] : [.height(360), .large])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(PERadius.sheet)
            .presentationBackground(PEColor.surfaceRaised)
    }
}
