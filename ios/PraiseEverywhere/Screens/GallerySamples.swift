import SwiftUI

/// Public-domain sample content from the design's component cards.
enum GallerySamples {
    static let hymn: [PEChartSection] = [
        PEChartSection(label: "Verse 1", lines: [
            PEChartLine(text: "A[G]mazing [G7]grace, how [C]sweet the [G]sound"),
            PEChartLine(text: "That [G]saved a [Em]wretch like [D]me", note: "softly here"),
        ]),
        PEChartSection(label: "Verse 2", lines: [PEChartLine(text: "'Twas [G]grace that [G7]taught my [C]heart to [G]fear")]),
        PEChartSection(repeatOf: "Verse 1"),
    ]
}
