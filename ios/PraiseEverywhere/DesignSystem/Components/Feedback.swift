import SwiftUI

// MARK: Banner

enum PEBannerTone {
    case announcement, info, offline, scheduled, unscheduled, danger
    var icon: String {
        switch self {
        case .announcement: "megaphone"; case .info: "info"; case .offline: "cloud-off"
        case .scheduled: "calendar-check"; case .unscheduled: "calendar-x"; case .danger: "circle-alert"
        }
    }
    var colors: (bg: Color, fg: Color) {
        switch self {
        case .announcement: (PEColor.warningSoft, PEColor.warningSoftText)
        case .info, .scheduled: (PEColor.accentSoft, PEColor.accentSoftText)
        case .offline, .unscheduled: (PEColor.surfaceSunken, PEColor.textSecondary)
        case .danger: (PEColor.dangerSoft, PEColor.dangerSoftText)
        }
    }
}

struct PEBanner<Action: View>: View {
    var tone: PEBannerTone = .announcement
    var icon: String?
    var title: String?
    var message: String?
    var onClose: (() -> Void)?
    @ViewBuilder var action: () -> Action

    var body: some View {
        let t = tone.colors
        HStack(alignment: .top, spacing: PESpace.s5) {
            PEIcon(name: icon ?? tone.icon, size: 20, color: t.fg).padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                if let title {
                    // The announcement title reads in the text colour: warning-soft-text on warning-soft is 4.2:1, under WCAG AA.
                    peLocalized(title).font(PEFont.sans(600, 15, relativeTo: .subheadline))
                        .foregroundStyle(tone == .offline || tone == .unscheduled || tone == .announcement ? PEColor.textPrimary : t.fg)
                }
                if let message { peLocalized(message).peText(.subhead) }
                action()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 14).padding(.trailing, onClose == nil ? 14 : 44).padding(.vertical, PESpace.s5)
        .background(t.bg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if let onClose {
                Button(action: onClose) { PEIcon(name: "x", size: 18, color: t.fg).frame(width: PELayout.hitMin, height: PELayout.hitMin).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel("Dismiss")
            }
        }
        .accessibilityElement(children: .contain)
    }
}

extension PEBanner where Action == EmptyView {
    init(tone: PEBannerTone = .announcement, icon: String? = nil, title: String? = nil, message: String? = nil, onClose: (() -> Void)? = nil) {
        self.init(tone: tone, icon: icon, title: title, message: message, onClose: onClose, action: { EmptyView() })
    }
}

// MARK: Progress ring

struct PEProgressRing: View {
    var value: Int
    var total: Int
    var size: CGFloat = 44
    var stroke: CGFloat = 4
    var label: String?
    /// The ring grows with the system text size so its count never clips. Both follow subheadline, which changes at every
    /// size step; caption2 holds 11 pt from extra small to large, which the Dynamic Type audit reads as partial support.
    @ScaledMetric(relativeTo: .subheadline) private var scale: CGFloat = 1

    var body: some View {
        let p = total > 0 ? min(1, Double(value) / Double(total)) : 0
        let size = self.size * scale
        ZStack {
            Circle().stroke(PEColor.borderStrong, lineWidth: stroke)
            Circle().trim(from: 0, to: p).stroke(PEColor.ready, style: StrokeStyle(lineWidth: stroke, lineCap: .round)).rotationEffect(.degrees(-90))
                .peAnimation(PEMotion.easeOutSlow, value: p)
            // The count keeps one line inside the circle: a long one, such as 122/198 while a folder of 198 files is read, shrinks
            // rather than breaking onto a second line or reaching the stroke. Four fifths of the inside's width keeps its line clear of
            // the stroke at every text size, where the circle and the count grow at different rates (issue #154).
            Text("\(value)/\(total)").font(PEFont.sans(700, (self.size * 0.27).rounded(), relativeTo: .subheadline)).monospacedDigit().foregroundStyle(PEColor.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.4)
                .frame(maxWidth: (size - stroke) * 0.8)
        }
        .frame(width: size, height: size).padding(stroke / 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label ?? "\(value) of \(total)")
    }
}
