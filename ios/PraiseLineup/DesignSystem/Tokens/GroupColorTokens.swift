import Domain
import SwiftUI

extension GroupColor {
    /// The tile behind a group's icon.
    var solid: Color { PLColor.token("look-\(rawValue)-solid") }
    /// The icon on that tile.
    var glyph: Color { PLColor.token("look-\(rawValue)-glyph") }
    /// A tag's background.
    var soft: Color { PLColor.token("look-\(rawValue)-soft") }
    /// A tag's words.
    var text: Color { PLColor.token("look-\(rawValue)-text") }
}

extension LookColor {
    /// The tile behind the icon.
    var solid: Color { pick(\.solid, \.solid) }
    /// The icon on that tile.
    var glyph: Color { pick(\.glyph, \.glyph) }
    /// A tag's background.
    var soft: Color {
        switch self {
        case .named(let color): color.soft
        case .custom(let color): color.color { UIColor($0.soft).withAlphaComponent($0.softOpacity) }
        }
    }
    /// A tag's words.
    var text: Color { pick(\.text, \.text) }

    private func pick(_ token: KeyPath<GroupColor, Color>, _ shade: KeyPath<CustomLookColor.Shades, CustomLookColor.RGB>) -> Color {
        switch self {
        case .named(let color): color[keyPath: token]
        case .custom(let color): color.color { UIColor($0[keyPath: shade]) }
        }
    }
}

extension CustomLookColor {
    /// One shade of this colour, following light and dark.
    fileprivate func color(_ shade: (Shades) -> UIColor) -> Color {
        let (light, dark) = (shade(shades(dark: false)), shade(shades(dark: true)))
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }

    /// The colour the system's picker answered, in sRGB.
    init(_ color: UIColor) {
        var (red, green, blue) = (CGFloat(0), CGFloat(0), CGFloat(0))
        color.getRed(&red, green: &green, blue: &blue, alpha: nil)
        func channel(_ value: CGFloat) -> Int { Int((min(1, max(0, value)) * 255).rounded()) }
        self.init(RGB(channel(red), channel(green), channel(blue)))
    }
}

extension UIColor {
    convenience init(_ color: CustomLookColor.RGB) {
        self.init(red: CGFloat(color.red) / 255, green: CGFloat(color.green) / 255, blue: CGFloat(color.blue) / 255, alpha: 1)
    }
}
