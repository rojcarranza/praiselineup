import SwiftUI

/// A song's reference links as buttons that open in Spotify, Apple Music or YouTube: the app when it is installed, the browser when it is not.
struct ReferenceLinkRow: View {
    let links: [ReferenceLink]
    @Environment(\.openURL) private var openURL

    var body: some View {
        if !links.isEmpty {
            PLFlowLayout(alignment: .center, spacing: PLSpace.s3) {
                ForEach(links) { link in
                    Button {
                        openURL(link.url)
                    } label: {
                        HStack(spacing: 6) {
                            PLIcon(name: link.service.icon, size: 14, color: PLColor.accentSoftText)
                            Text(link.service.name).font(PLFont.sans(600, 14, relativeTo: .subheadline)).foregroundStyle(PLColor.accentSoftText)
                        }
                        .padding(.horizontal, 12).frame(minHeight: PLLayout.hitMin)
                        .background(PLColor.accentSoft, in: Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(PLPressStyle(scale: PLLayout.pressScale, dims: false))
                    .accessibilityLabel("Open in \(link.service.name)")
                    .accessibilityIdentifier("reference-link-\(link.service)")
                }
            }
        }
    }
}
