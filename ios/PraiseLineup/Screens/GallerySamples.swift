import ChordKit
import SwiftUI

/// Public-domain sample content from the design's component cards.
enum GallerySamples {
    static let hymn: [ChartSectionModel] = ChordPro.parse(
        """
        {start_of_verse: Verse 1}
        A[G]mazing [G7]grace, how [C]sweet the [G]sound
        That [G]saved a [Em]wretch like [D]me
        {comment: softly here}
        {end_of_verse}
        {start_of_verse: Verse 2}
        'Twas [G]grace that [G7]taught my [C]heart to [G]fear
        {end_of_verse}
        {chorus: Verse 1}
        """
    ).sections
}
