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
