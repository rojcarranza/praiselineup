import SwiftUI

// MARK: Avatar

/// A person's initials, or their profile photo when the phone has one (PLS-569): this person's own by `userID`, anyone else by their name,
/// which must match exactly one member of the open group. Without `ProfilePhotos` in the environment (the gallery) it is always initials.
struct PLAvatar: View {
    let name: String
    var userID: UUID?
    var size: CGFloat = 32
    var ready = false
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    @Environment(ProfilePhotos.self) private var photos: ProfilePhotos?

    init(name: String, userID: UUID? = nil, size: CGFloat = 32, ready: Bool = false) {
        self.name = name
        self.userID = userID
        self.size = size
        self.ready = ready
    }

    private var photo: UIImage? { userID.map { photos?.image(of: $0) } ?? photos?.image(named: name) }

    /// The bundle's five tints; the dawn and sky pairs take dark initials because dawn-600 on dawn-100 (3.8:1) and sky-500 on
    /// sky-50 (4.0:1) miss WCAG AA for initials-sized text, which the accessibility audit gate measures.
    private static let hues: [(String, String)] = [
        ("green-100", "green-800"), ("dawn-100", "linen-700"), ("sky-50", "linen-700"), ("linen-100", "linen-700"), ("red-50", "red-600"),
    ]

    private var initials: String { String(name.split(separator: " ").compactMap(\.first).prefix(2)).uppercased() }
    private var hue: (String, String) {
        let sum = name.unicodeScalars.reduce(0) { ($0 + Int($1.value)) % Self.hues.count }
        return Self.hues[sum]
    }

    var body: some View {
        let size = self.size * scale
        return ZStack(alignment: .bottomTrailing) {
            Circle().fill(PLColor.palette(hue.0))
                .frame(width: size, height: size)
                // Initials never go under 12 pt: a 10 pt label reads as partial Dynamic Type support in the accessibility audit.
                .overlay(
                    Text(initials).font(PLFont.sans(600, max(12, (self.size * 0.4).rounded()), relativeTo: .body)).foregroundStyle(PLColor.palette(hue.1))
                        .accessibilityHidden(true)
                )
                .overlay {
                    if let photo {
                        Image(uiImage: photo).resizable().scaledToFill().frame(width: size, height: size).clipShape(Circle()).accessibilityHidden(true)
                    }
                }
            if ready {
                let d = max(14, size * 0.42)
                Circle().fill(PLColor.ready).frame(width: d, height: d)
                    .overlay(PLIcon(name: "check", size: max(9, size * 0.26), color: .white))
                    .overlay(Circle().strokeBorder(PLColor.surfaceCard, lineWidth: 2))
                    .offset(x: 2, y: 2)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ready ? String(localized: "\(name), ready") : name)
    }
}
