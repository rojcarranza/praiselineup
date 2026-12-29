import Foundation

/// The colour of a look: one of the nine named ones, or any colour the person picked.
public enum LookColor: Hashable, Sendable {
    case named(GroupColor)
    case custom(CustomLookColor)

    /// The key the server keeps: a colour's name, or `#rrggbb` in lower case.
    public var key: String {
        switch self {
        case .named(let color): color.rawValue
        case .custom(let color): color.hex
        }
    }

    public init?(key: String) {
        if let color = GroupColor(rawValue: key) {
            self = .named(color)
        } else if let color = CustomLookColor(hex: key) {
            self = .custom(color)
        } else {
            return nil
        }
    }
}

/// A colour a person picked themselves. The app keeps the colour as picked and draws shades of it, darkened in light mode and lightened in
/// dark mode just far enough that the icon on the tile and the words on the tag read at 4.5:1 or better.
public struct CustomLookColor: Hashable, Sendable {
    /// One colour, each channel 0 to 255.
    public struct RGB: Hashable, Sendable {
        public var red, green, blue: Int

        public init(_ red: Int, _ green: Int, _ blue: Int) {
            self.red = red
            self.green = green
            self.blue = blue
        }
    }

    /// What a look draws with. `softOpacity` is how much of the tag's background covers what lies under it.
    public struct Shades: Hashable, Sendable {
        public var solid, glyph, soft, text: RGB
        public var softOpacity: Double
    }

    public let picked: RGB

    /// Channels outside 0 to 255, which a wide-gamut picker can answer, take the nearest end.
    public init(_ color: RGB) {
        func inRange(_ value: Int) -> Int { min(255, max(0, value)) }
        picked = RGB(inRange(color.red), inRange(color.green), inRange(color.blue))
    }

    /// Reads `#rrggbb` in lower case, the only form the server keeps.
    public init?(hex: String) {
        let digits = Array(hex.utf8.dropFirst())
        guard hex.utf8.first == UInt8(ascii: "#"), digits.count == 6 else { return nil }
        var value = 0
        for digit in digits {
            switch digit {
            case UInt8(ascii: "0")...UInt8(ascii: "9"): value = value * 16 + Int(digit - UInt8(ascii: "0"))
            case UInt8(ascii: "a")...UInt8(ascii: "f"): value = value * 16 + Int(digit - UInt8(ascii: "a")) + 10
            default: return nil
            }
        }
        picked = RGB(value >> 16, (value >> 8) & 255, value & 255)
    }

    public var hex: String {
        "#"
            + [picked.red, picked.green, picked.blue].map { channel in
                let digits = String(channel, radix: 16)
                return digits.count == 1 ? "0" + digits : digits
            }.joined()
    }

    private static let white = RGB(255, 255, 255)
    private static let black = RGB(0, 0, 0)
    /// The dark look tokens' glyph (`--look-*-glyph`), which is also darker than every dark surface a tag sits on.
    private static let night = RGB(11, 18, 14)

    public func shades(dark: Bool) -> Shades {
        if dark {
            let solid = Self.reach(picked, toward: Self.white, on: Self.night, ratio: 4.5)
            // 9:1 on night leaves the words above 4.5:1 once the tint and a lighter surface lie under them.
            return Shades(
                solid: solid, glyph: Self.night, soft: solid, text: Self.reach(picked, toward: Self.white, on: Self.night, ratio: 9), softOpacity: 0.16)
        }
        let soft = Self.mix(picked, Self.white, 0.9)
        return Shades(
            solid: Self.reach(picked, toward: Self.black, on: Self.white, ratio: 4.5), glyph: Self.white, soft: soft,
            text: Self.reach(picked, toward: Self.black, on: soft, ratio: 6), softOpacity: 1)
    }

    /// Moves a colour toward another in steps of a twentieth until it reads on `background` at `ratio` to one.
    private static func reach(_ color: RGB, toward end: RGB, on background: RGB, ratio: Double) -> RGB {
        var step = 0
        var shade = color
        while contrast(shade, background) < ratio, step < 20 {
            step += 1
            shade = mix(color, end, Double(step) / 20)
        }
        return shade
    }

    private static func mix(_ a: RGB, _ b: RGB, _ share: Double) -> RGB {
        func channel(_ x: Int, _ y: Int) -> Int { Int((Double(x) * (1 - share) + Double(y) * share).rounded()) }
        return RGB(channel(a.red, b.red), channel(a.green, b.green), channel(a.blue, b.blue))
    }

    /// WCAG 2 contrast.
    private static func contrast(_ a: RGB, _ b: RGB) -> Double {
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    private static let linear: [Double] = (0...255).map {
        let value = Double($0) / 255
        return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }

    private static func luminance(_ color: RGB) -> Double {
        0.2126 * linear[color.red] + 0.7152 * linear[color.green] + 0.0722 * linear[color.blue]
    }
}
