import Domain
import SwiftUI

extension SongProgress {
    /// How a song row draws the mark (`PLProgressBadge`).
    var label: PLProgressLabel { PLProgressLabel(title: title, tone: self == .learning ? .neutral : self == .canPlay ? .accent : .solid) }
}
