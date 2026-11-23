import SwiftUI

// MARK: Nav bar

/// A custom large-title header (eyebrow, Newsreader title, leading and trailing controls).
/// Screens inside the app's NavigationStack use the system bar styled by `PLAppearance`; this is for custom chrome.
struct PLNavBar<Leading: View, Trailing: View>: View {
    let title: String
    var eyebrow: String?
    var large = true
    var backLabel: String?
    var onBack: (() -> Void)?
    @ViewBuilder var leading: () -> Leading
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: PLSpace.s4) {
                HStack(spacing: PLSpace.s4) {
                    if let onBack {
                        Button(action: onBack) {
                            HStack(spacing: 2) {
                                PLIcon(name: "chevron-left", size: 24, color: PLColor.accent)
                                if let backLabel { Text(backLabel).plText(.body, color: PLColor.accent) }
                            }
                            .frame(minHeight: PLLayout.navBarHeight)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(backLabel.map { String(localized: "Back to \($0)") } ?? String(localized: "Back"))
                    }
                    leading()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !large {
                    plLocalized(title).plText(.headline).lineLimit(1).accessibilityAddTraits(.isHeader)
                }
                HStack(spacing: PLSpace.s4) { trailing() }.frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, PLSpace.s5)
            .frame(minHeight: PLLayout.navBarHeight)
            if large {
                VStack(alignment: .leading, spacing: 2) {
                    if let eyebrow { Text(eyebrow).plText(.overline, color: PLColor.accent) }
                    plLocalized(title).plText(.displayL).accessibilityAddTraits(.isHeader)
                }
                .padding(.horizontal, PLLayout.screenMargin).padding(.top, 2).padding(.bottom, 10)
            }
        }
    }
}

extension PLNavBar where Leading == EmptyView {
    init(title: String, eyebrow: String? = nil, large: Bool = true, backLabel: String? = nil, onBack: (() -> Void)? = nil,
         @ViewBuilder trailing: @escaping () -> Trailing) {
        self.init(title: title, eyebrow: eyebrow, large: large, backLabel: backLabel, onBack: onBack, leading: { EmptyView() }, trailing: trailing)
    }
}

extension PLNavBar where Leading == EmptyView, Trailing == EmptyView {
    init(title: String, eyebrow: String? = nil, large: Bool = true, backLabel: String? = nil, onBack: (() -> Void)? = nil) {
        self.init(title: title, eyebrow: eyebrow, large: large, backLabel: backLabel, onBack: onBack, leading: { EmptyView() }, trailing: { EmptyView() })
    }
}

// MARK: Tab bar

struct PLTabItem: Identifiable, Hashable {
    let id: String
    let label: String
    let icon: String
    var badge: Int = 0
}

/// The design's floating glass tab bar. The app shell uses the system tab bar (also glass on this OS) tinted from the same tokens.
struct PLTabBar: View {
    let tabs: [PLTabItem]
    @Binding var selection: String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(tabs) { t in
                let on = t.id == selection
                Button { selection = t.id } label: {
                    VStack(spacing: 3) {
                        PLIcon(name: t.icon, size: 23, color: on ? PLColor.accent : PLColor.textPrimary)
                        Text(t.label).font(PLFont.sans(600, 11, relativeTo: .caption)).foregroundStyle(on ? PLColor.accent : PLColor.textPrimary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background { if on { Capsule().fill(PLColor.accentSoft) } }
                    .overlay(alignment: .topTrailing) {
                        if t.badge > 0 {
                            Text("\(t.badge)").font(PLFont.sans(700, 10, relativeTo: .caption)).foregroundStyle(.white)
                                .padding(.horizontal, 4).frame(minWidth: 16, minHeight: 16)
                                .background(PLColor.danger, in: Capsule()).padding(.top, 5).padding(.trailing, 18)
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
        .plGlass(in: Capsule())
        .plAnimation(PLMotion.easeOut, value: selection)
    }
}

// MARK: Sheet

/// Sheet content: title row with a close button, scrolling body and an optional footer.
/// Present it with `.plSheet` so the detent, corner radius and surface follow the design.
struct PLSheetContent<Content: View, Footer: View>: View {
    let title: String
    var onClose: (() -> Void)?
    /// For a sheet too short to keep a footer under its body: the footer sits between the title and the close button, and the sheet gives up its spare padding.
    /// An empty title leaves the footer the whole row.
    var footerInTitleRow = false
    @ViewBuilder var content: () -> Content
    @ViewBuilder var footer: () -> Footer

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: PLSpace.s4) {
                if !title.isEmpty { plLocalized(title).plText(.title3).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader) }
                if footerInTitleRow { footer() }
                if let onClose { PLIconButton(icon: "x", variant: .secondary, size: 32, label: "Close", action: onClose) }
            }
            .padding(.leading, 20).padding(.trailing, PLSpace.s5).padding(.top, footerInTitleRow ? PLSpace.s5 : PLSpace.s8).padding(.bottom, footerInTitleRow ? PLSpace.s2 : PLSpace.s4)
            ScrollView { content().padding(.horizontal, 20).padding(.top, PLSpace.s2).padding(.bottom, PLSpace.s4).frame(maxWidth: .infinity, alignment: .leading) }
            let f = footer()
            if Footer.self != EmptyView.self, !footerInTitleRow { f.padding(.horizontal, 20).padding(.top, PLSpace.s4) }
        }
        .padding(.bottom, footerInTitleRow ? 0 : PLSpace.s4)
        .background(PLColor.surfaceRaised)
    }
}

extension PLSheetContent where Footer == EmptyView {
    init(title: String, onClose: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, onClose: onClose, content: content, footer: { EmptyView() })
    }
}

enum PLSheetDetent { case auto, tall, medium, large }

extension PLSheetDetent {
    /// The sheet's height for a keyboard whose top is at `keyboardTop` (nil while none is up) that stops short of the system's lower top floor.
    /// With the keyboard up, a large sheet rises to one of two floors, 42 or 76 points from the screen's top, by whether the app has turned since launch;
    /// a sheet below both sits on the keyboard in one place (task PREB-48). 76 is the lower floor measured on iOS 27.0 and 27.2.
    static func height(clearOfKeyboardTop keyboardTop: CGFloat?) -> CGFloat {
        min(keyboardTop == nil ? 640 : 600, (keyboardTop ?? .infinity) - 76)
    }
}

extension View {
    /// Reports the top edge of the on-screen keyboard, or nil when none reaches the screen's bottom (hidden, or floating).
    func onKeyboardTop(_ perform: @escaping (CGFloat?) -> Void) -> some View {
        onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            #if PL_SHARE_EXTENSION
            // A share extension has no UIApplication: its one screen is the main one.
            let screenHeight: CGFloat? = UIScreen.main.bounds.height
            #else
            let screenHeight = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen.bounds.height
            #endif
            guard let end = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect, let screen = screenHeight else { return }
            perform(end.minY < screen && end.maxY >= screen ? end.minY : nil)
        }
    }
}

/// Gives a sheet the height of `PLSheetDetent.height(clearOfKeyboardTop:)`, following the keyboard.
private struct KeyboardFittedDetent: ViewModifier {
    @State private var keyboardTop: CGFloat?
    func body(content: Content) -> some View {
        content
            .presentationDetents([.height(PLSheetDetent.height(clearOfKeyboardTop: keyboardTop))])
            .onKeyboardTop { keyboardTop = $0 }
    }
}

extension View {
    func plSheet<Sheet: View>(isPresented: Binding<Bool>, detent: PLSheetDetent = .medium, takesTyping: Bool = false, followsKeyboard: Bool = false, @ViewBuilder content: @escaping () -> Sheet) -> some View {
        sheet(isPresented: isPresented) { content().plSheetPresentation(detent, takesTyping: takesTyping, followsKeyboard: followsKeyboard) }
    }

    func plSheet<Item: Identifiable, Sheet: View>(item: Binding<Item?>, detent: PLSheetDetent = .medium, takesTyping: Bool = false, followsKeyboard: Bool = false, @ViewBuilder content: @escaping (Item) -> Sheet) -> some View {
        sheet(item: item) { content($0).plSheetPresentation(detent, takesTyping: takesTyping, followsKeyboard: followsKeyboard) }
    }

    /// A column's background, down to the bottom of the screen. As with a sheet, only a screen that takes typing leaves room for the keyboard;
    /// its background reaches past that room, so a keyboard that is not there (see below) leaves no band of another colour.
    func plScreenBackground(_ colour: Color = PLColor.bgApp, takesTyping: Bool = false) -> some View {
        background { colour.ignoresSafeArea() }
            .ignoresSafeArea(takesTyping ? [] : .keyboard)
    }

    /// Only a sheet that takes typing leaves room for the keyboard. On an iPad rotated after launch, once any keyboard has been up, UIKit
    /// goes on reporting one that is not there, and a sheet that made room for it would leave its body no height at all.
    fileprivate func plSheetPresentation(_ detent: PLSheetDetent, takesTyping: Bool, followsKeyboard: Bool) -> some View {
        ignoresSafeArea(takesTyping ? [] : .keyboard)
            .modifier(SheetDetents(detent: detent, followsKeyboard: followsKeyboard))
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(PLRadius.sheet)
            .presentationBackground(PLColor.surfaceRaised)
    }
}

private struct SheetDetents: ViewModifier {
    let detent: PLSheetDetent
    let followsKeyboard: Bool

    @ViewBuilder func body(content: Content) -> some View {
        if followsKeyboard {
            content.modifier(KeyboardFittedDetent())
        } else {
            content.presentationDetents(detent == .large ? [.large] : detent == .medium ? [.medium, .large] : detent == .tall ? [.height(470), .large] : [.height(360), .large])
        }
    }
}
