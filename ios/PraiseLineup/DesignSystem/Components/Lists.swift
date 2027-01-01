import Domain
import SwiftUI

// MARK: List group

/// A rounded group of rows with an optional header and footer. Separators are drawn between rows.
struct PLListGroup<Content: View>: View {
    var header: String?
    var footer: String?
    var inset = true
    /// Where separators start (16 for plain rows, 58 under a row icon).
    var separatorInset: CGFloat = 16
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let header {
                plLocalized(header).font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary)
                    .padding(.horizontal, PLSpace.s6).accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) {
                Group(subviews: content()) { subviews in
                    let _ = PLListGroupLimit.check(rows: subviews.count, header: header)
                    ForEach(Array(subviews.enumerated()), id: \.offset) { i, view in
                        view
                        if i < subviews.count - 1 {
                            Rectangle().fill(PLColor.separator).frame(height: 0.5).padding(.leading, separatorInset)
                        }
                    }
                }
            }
            // One clip over the rows as a whole. Without the group SwiftUI gives each text near a corner a clip layer of its own, and a text moved into
            // a new one while a launch route's page settles its width can draw at 1x, which blurred Lineup published on the iPhone Duo (PREB-66).
            .compositingGroup()
            .background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.lg, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: PLRadius.lg, style: .continuous))
            .plShadow(.xs)
            if let footer {
                plLocalized(footer).plText(.footnote, color: PLColor.textSecondary).padding(.horizontal, PLSpace.s6)
            }
        }
        .padding(.horizontal, inset ? PLLayout.screenMargin : 0)
    }
}

/// A `PLListGroup` builds and lays out every row, so a Debug build stops at more than 100 of them: a list that long is a `PLList`.
/// Add from library drew all 1,182 Songbook songs in one and took 4.9 s to open and 3.7 s a letter (PLS-1116), and UI tests pass such a
/// list because they wait out the freeze, so only a stop in the build that tests run on can keep it from coming back.
enum PLListGroupLimit {
    static let rows = 100

    /// The words of the stop for a list of `count` rows, or nil when the list is short enough.
    static func message(rows count: Int, header: String?) -> String? {
        guard count > rows else { return nil }
        let name = header.map { "the list headed \"\($0)\"" } ?? "a list with no header"
        return "PLListGroup holds \(count) rows in \(name); above \(rows) rows draw it with PLList."
    }

    static func check(rows count: Int, header: String?) {
        #if DEBUG
            if let message = message(rows: count, header: header) { fatalError(message) }
        #endif
    }
}

/// The list every screen draws a collection the store keeps with (PLS-1234 part 3): it takes the items, and a row is built when it scrolls
/// near the screen, so a list cannot be drawn eager by forgetting to ask. `PLListGroup` builds and lays out every row, which at 559 Library
/// songs took 0.2 to 0.7 s on every redraw (PLS-567); it stays for the handful of rows a screen writes out by hand, and
/// `ios/Tools/check_lazy_lists.py` fails a `ForEach` over a store collection written anywhere else.
///
/// `.group` is a header, separators, corners and a shadow around the rows, as `PLListGroup` draws them; `.plain` is the rows alone, each
/// one a card of its own, with a gap between them.
struct PLList<Data: RandomAccessCollection, Row: View, Empty: View>: View where Data.Element: Identifiable {
    enum Style {
        case group
        case plain(spacing: CGFloat)
    }

    var header: String?
    var footer: String?
    var inset = true
    var separatorInset: CGFloat = 16
    var style = Style.group
    let items: Data
    @ViewBuilder var row: (Data.Element) -> Row
    /// Shown inside the group when there are no rows.
    @ViewBuilder var empty: () -> Empty

    var body: some View {
        switch style {
        case .group: grouped
        case .plain(let spacing): LazyVStack(alignment: .leading, spacing: spacing) { ForEach(items) { row($0) } }
        }
    }

    private var grouped: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let header {
                plLocalized(header).font(PLFont.sans(600, 13, relativeTo: .footnote)).foregroundStyle(PLColor.textSecondary)
                    .padding(.horizontal, PLSpace.s6).accessibilityAddTraits(.isHeader)
            }
            LazyVStack(spacing: 0) {
                let first = items.first?.id
                ForEach(items) { item in
                    row(item).overlay(alignment: .top) {
                        if item.id != first { Rectangle().fill(PLColor.separator).frame(height: 0.5).padding(.leading, separatorInset) }
                    }
                }
                if items.isEmpty { empty() }
            }
            // One clip over the rows as a whole, as in `PLListGroup` (PREB-66).
            .compositingGroup()
            .background(PLColor.surfaceCard, in: RoundedRectangle(cornerRadius: PLRadius.lg, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: PLRadius.lg, style: .continuous))
            .plShadow(.xs)
            if let footer {
                plLocalized(footer).plText(.footnote, color: PLColor.textSecondary).padding(.horizontal, PLSpace.s6)
            }
        }
        .padding(.horizontal, inset ? PLLayout.screenMargin : 0)
    }
}

extension PLList where Empty == EmptyView {
    init(
        header: String? = nil, footer: String? = nil, inset: Bool = true, separatorInset: CGFloat = 16, style: Style = .group, items: Data,
        @ViewBuilder row: @escaping (Data.Element) -> Row
    ) {
        self.init(header: header, footer: footer, inset: inset, separatorInset: separatorInset, style: style, items: items, row: row) { EmptyView() }
    }
}

// MARK: List row

enum PLRowAccessory { case none, chevron, check }

/// A row icon's tile: its colour and the colour of the glyph on it. Every pair reads at 4.5:1 or better in light and dark (PLS-91,
/// PLS-147), which the accessibility audit reads from pictures of the pages that show them. A tile keeps the design's colour wherever
/// a glyph can read on it, with the glyph in night where white cannot, as on the design's gold group tile. On green-500 and sky-500
/// neither white nor night reaches 4.5:1, so those tiles move a step darker, where white does.
enum PLRowTile {
    /// App features: the accent fill, its glyph in text-on-accent (the light theme's own, night on dark mode's lime, where white read at 1.3:1).
    case accent
    /// Dawn gold (dawn-500), with a night glyph: white read at 2.9:1.
    case dawn
    /// The warning colour, dawn gold, with a night glyph.
    case warning
    /// Shout orange (shout-500), with a night glyph: white read at 2.9:1.
    case shout
    /// Green-700, with a white glyph: on green-500 white read at 4.3:1 and night at 4.4:1. Green-600 is light mode's accent, which
    /// Create a song would then share with Import a chord sheet beside it.
    case green
    /// Light mode's sky group tile, with a white glyph, in both modes: on sky-500 white read at 4.497:1 and night at 4.2:1.
    case sky
    /// Red-500, with a white glyph.
    case red
    /// Light mode's danger colour, with a white glyph, in both modes: on dark mode's lighter one white reads at 3.0:1.
    case danger
    /// Night-500, with a white glyph.
    case night
    /// The secondary text colour, with a white glyph in light mode and night in dark, where it is pale and white read at 2.2:1.
    case secondary

    /// The tile's colour in light or dark, from the design's tokens.
    func tile(dark: Bool) -> PLColorValue {
        let theme = dark ? DesignTokens.dark : PLLightTheme.current.colors
        let value: PLColorValue? =
            switch self {
            case .accent: theme["accent-fill"]
            case .dawn: DesignTokens.palette["dawn-500"]
            case .warning: theme["warning"]
            case .shout: DesignTokens.palette["shout-500"]
            case .green: DesignTokens.palette["green-700"]
            // In dark mode the sky group tile turns pale, for a night glyph; a row keeps the light one in both, as its other tiles keep theirs.
            case .sky: DesignTokens.light["look-sky-solid"]
            case .red: DesignTokens.palette["red-500"]
            case .danger: DesignTokens.light["danger"]
            case .night: DesignTokens.palette["night-500"]
            case .secondary: theme["text-secondary"]
            }
        guard let value else { preconditionFailure("No colour token for the \(self) row tile") }
        return value
    }

    /// The glyph's colour on the tile in light or dark.
    func glyph(dark: Bool) -> PLColorValue {
        let value: PLColorValue? =
            switch self {
            case .accent: (dark ? DesignTokens.dark : PLLightTheme.current.colors)["text-on-accent"]
            case .dawn, .warning, .shout: DesignTokens.palette["night-900"]
            case .secondary: DesignTokens.palette[dark ? "night-900" : "linen-0"]
            case .green, .sky, .red, .danger, .night: DesignTokens.palette["linen-0"]
            }
        guard let value else { preconditionFailure("No colour token for the glyph on the \(self) row tile") }
        return value
    }

    var color: Color { Self.following(light: tile(dark: false), dark: tile(dark: true)) }
    var glyphColor: Color { Self.following(light: glyph(dark: false), dark: glyph(dark: true)) }

    private static func following(light: PLColorValue, dark: PLColorValue) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark.uiColor : light.uiColor })
    }
}

/// A company whose sign-in a row or button is about, with the ground and edge its brand guidelines allow behind its mark (issue #1269).
enum PLSignInBrand {
    case apple, google

    /// Apple's logo is black or white and nothing else. Google's G sits on white or on Google's own near-black, never on another colour,
    /// and dark mode's card is a green one.
    func ground(dark: Bool) -> Color {
        switch self {
        case .apple: dark ? .white : .black
        case .google: dark ? Color(red: 0x13 / 255, green: 0x13 / 255, blue: 0x14 / 255) : .white
        }
    }

    /// The 1 pt edge Google draws inside its ground; Apple's has none.
    func edge(dark: Bool) -> Color {
        switch self {
        case .apple: .clear
        case .google: dark ? Color(red: 0x8E / 255, green: 0x91 / 255, blue: 0x8F / 255) : Color(red: 0x74 / 255, green: 0x77 / 255, blue: 0x75 / 255)
        }
    }
}

/// Apple's logo or Google's G on its own ground, the size of a row icon's tile. The G's pictures have Google's light or dark ground drawn
/// into them, so on any other colour the G shows in a square.
struct PLSignInTile: View {
    let brand: PLSignInBrand
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        Group {
            switch brand {
            case .apple: Image(systemName: "apple.logo").font(.system(size: 14, weight: .medium)).foregroundStyle(dark ? .black : .white)
            case .google: Image("GoogleG").resizable().frame(width: 15, height: 15)
            }
        }
        .frame(width: 30, height: 30)
        .background(brand.ground(dark: dark), in: shape)
        .overlay(shape.strokeBorder(brand.edge(dark: dark), lineWidth: 1))
        .accessibilityHidden(true)
    }
}

struct PLListRow<Trailing: View>: View {
    var icon: String?
    /// The icon's tile and its glyph's colour; app features keep the accent.
    var tile: PLRowTile = .accent
    /// A group's own mark instead of an icon on a tile (PLS-89).
    var look: GroupLook?
    /// A sign-in company's own mark instead of an icon on a tile (issue #1269). The row's words name the company already.
    var signIn: PLSignInBrand?
    /// A person's avatar (initials) instead of an icon on a tile, for the Profile row (PLS-569). The row's words name the person already.
    var avatar: String?
    /// The account whose photo the avatar shows, when it is the person's own.
    var avatarID: UUID?
    let title: String
    var subtitle: String?
    var detail: String?
    var accessory: PLRowAccessory = .none
    var destructive = false
    /// True for a row whose title and subtitle are the app's own words: at the accessibility text sizes they then break only between
    /// words, and a word wider than the row scales down to fit (issue #407). Rows that show what people typed keep the system's wrapping.
    var wholeWords = false
    /// The title and detail are a person's own words, shown as typed and never translated.
    var verbatim = false
    var action: (() -> Void)?
    @ViewBuilder var trailing: () -> Trailing
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let row = HStack(spacing: PLSpace.s5) {
            let words = VStack(alignment: .leading, spacing: 2) {
                line(title, .body, color: destructive ? PLColor.danger : PLColor.textPrimary)
                if let subtitle { line(subtitle, .subhead, color: PLColor.textSecondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let look {
                HStack(spacing: PLSpace.s5) {
                    PLGroupMark(look: look)
                    words
                }
                .accessibilityElement(children: .combine)
            } else if let signIn {
                HStack(spacing: PLSpace.s5) {
                    PLSignInTile(brand: signIn)
                    words
                }
                .accessibilityElement(children: .combine)
            } else if let avatar {
                HStack(spacing: PLSpace.s5) {
                    PLAvatar(name: avatar, userID: avatarID, size: 44).accessibilityHidden(true)
                    words
                }
                .accessibilityElement(children: .combine)
            } else if let icon {
                // The tile and its words read as one element: alone, a tile such as Smallest text size's "AA" is text no
                // element holds, which the accessibility audit reports.
                HStack(spacing: PLSpace.s5) {
                    PLIcon(name: icon, size: 17, color: tile.glyphColor).frame(width: 30, height: 30)
                        .background(tile.color, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    words
                }
                .accessibilityElement(children: .combine)
            } else {
                words
            }
            if let detail {
                PLFont.sansText(verbatim ? detail : plLocalizedString(detail), .body, typeSize: typeSize).plText(.body, color: PLColor.textSecondary)
            }
            trailing()
            switch accessory {
            case .chevron: PLIcon(name: "chevron-right", size: 18, color: PLColor.textTertiary)
            case .check: PLIcon(name: "check", size: 20, color: PLColor.accent)
            case .none: EmptyView()
            }
        }
        .padding(.horizontal, PLSpace.s6).padding(.vertical, PLSpace.s4)
        .frame(minHeight: PLLayout.rowHeight)
        .contentShape(Rectangle())
        if let action {
            Button(action: action) { row }.buttonStyle(PLRowPressStyle())
        } else {
            row
        }
    }

    @ViewBuilder private func line(_ text: String, _ style: PLText, color: Color) -> some View {
        if wholeWords {
            PLWholeWords(verbatim ? text : plLocalizedString(text)).plText(style, color: color)
        } else {
            PLFont.sansText(verbatim ? text : plLocalizedString(text), style, typeSize: typeSize).plText(style, color: color)
        }
    }
}

extension PLListRow where Trailing == EmptyView {
    init(
        icon: String? = nil, tile: PLRowTile = .accent, look: GroupLook? = nil, signIn: PLSignInBrand? = nil, avatar: String? = nil,
        avatarID: UUID? = nil, title: String, subtitle: String? = nil, detail: String? = nil,
        accessory: PLRowAccessory = .none, destructive: Bool = false, wholeWords: Bool = false, verbatim: Bool = false, action: (() -> Void)? = nil
    ) {
        self.init(
            icon: icon, tile: tile, look: look, signIn: signIn, avatar: avatar, avatarID: avatarID, title: title, subtitle: subtitle, detail: detail,
            accessory: accessory, destructive: destructive, wholeWords: wholeWords, verbatim: verbatim, action: action, trailing: { EmptyView() })
    }
}

struct PLRowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(configuration.isPressed ? PLColor.surfaceSunken : .clear)
    }
}

// MARK: Song row

struct PLSongRow: View {
    var index: Int?
    let title: String
    var artist: String?
    var keyName: String?
    var tempo: Int?
    var time: String?
    var starter = false
    /// The look this person gave the Songbook: its badge then shows that icon and colour.
    var starterLook: GroupLook?
    var combined = false
    /// Whose song this is when the person is in a group: the library's name, "Mine" by default, or a group's name.
    var owner: String?
    /// The owning group's look, when the owner is a group: its tag then shows the icon in the group's colour (PLS-89).
    var ownerLook: GroupLook?
    /// The owner's full name for VoiceOver, when `owner` is its short form.
    var ownerSpoken: String?
    /// The owner is the person's own library name, shown as typed.
    var ownerVerbatim = false
    /// nil hides the ready mark.
    var ready: Bool?
    var notTeamKey = false
    /// "Last used Sun 8 Nov" under the song while planning; `lastUsedRecent` turns it amber.
    var lastUsed: String?
    var lastUsedRecent = false
    /// What the key chip reads as when it holds something else (a drummer's tempo).
    var keyLabel: String?
    /// The person's own progress mark on the song (PLS-975), shown under its line; nil shows nothing.
    var progress: PLProgressLabel?
    /// The server refused this new song, so the group does not have it.
    var notSent = false
    /// The library the song is from, whose tile ends the row in a list that mixes libraries (issue #1260).
    var library: PLLibraryMark?
    var action: (() -> Void)?

    @Environment(\.dynamicTypeSize) private var typeSize

    /// A part a song does not have, such as writers on a picture sheet, is left out rather than leaving a dot (PLS-50).
    private var subtitle: String {
        [artist, time, tempo.map { "\($0) BPM" }].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// The row with the person's progress mark under its line (PLS-975).
    func progress(_ label: PLProgressLabel?) -> PLSongRow {
        var row = self
        row.progress = label
        return row
    }

    func notSent(_ refused: Bool) -> PLSongRow {
        var row = self
        row.notSent = refused
        return row
    }
    var body: some View {
        // At the largest text size the key and ready mark go under the song, which then has the row's width and shows its words whole (PREB-44).
        // A library's tile beside the key takes that width two sizes sooner.
        let large = typeSize >= (library == nil ? .accessibility5 : .accessibility3)
        let parts = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: PLSpace.s3)) : AnyLayout(HStackLayout(spacing: PLSpace.s5))
        let row = HStack(alignment: large ? .firstTextBaseline : .center, spacing: PLSpace.s5) {
            // Secondary rather than the bundle's tertiary: tertiary text is 3.1:1 on a card, under WCAG AA for a row number.
            if let index { Text("\(index)").font(PLText.mono.font).foregroundStyle(PLColor.textSecondary).fixedSize().frame(minWidth: 20) }
            parts {
                VStack(alignment: .leading, spacing: 3) {
                    // At the accessibility text sizes the badges go under the title, so neither shares the width with the other (PREB-42).
                    // Fixed vertically because a badge's height gives way first, down to a line through its word.
                    let badges = Group {
                        if starter {
                            if let starterLook {
                                PLGroupTag(look: starterLook, name: String(localized: "Songbook"))
                            } else {
                                PLBadge(text: "Songbook", tone: .starter, icon: "file-music", compact: true)
                            }
                        }
                        if combined { PLBadge(text: "Combined", tone: .accent, icon: "layers", compact: true) }
                        if let owner {
                            if let ownerLook {
                                PLGroupTag(look: ownerLook, name: owner, spoken: ownerSpoken)
                            } else {
                                PLBadge(text: owner, tone: .neutral, compact: true, verbatim: ownerVerbatim)
                            }
                        }
                    }
                    let stacked = VStackLayout(alignment: .leading, spacing: PLSpace.s3)
                    // The Songbook badge is wider than a word: when it and the title do not fit on one line, it goes under the title instead of squeezing the title onto a second line.
                    Group {
                        if starter && !typeSize.isAccessibilitySize {
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: PLSpace.s3) {
                                    PLWholeWords(title).plText(.headline).fixedSize(horizontal: true, vertical: false)
                                    badges
                                }
                                stacked {
                                    PLWholeWords(title).plText(.headline)
                                    badges
                                }
                            }
                        } else {
                            let titleLine = typeSize.isAccessibilitySize ? AnyLayout(stacked) : AnyLayout(HStackLayout(spacing: PLSpace.s3))
                            titleLine {
                                PLWholeWords(title).plText(.headline)
                                badges
                            }
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if !subtitle.isEmpty { PLWholeWords(subtitle).plText(.subhead, color: PLColor.textSecondary) }
                    if let lastUsed { PLBadge(text: lastUsed, tone: lastUsedRecent ? .warning : .neutral, compact: true) }
                    if let progress { PLProgressBadge(progress: progress) }
                    if notSent { PLBadge(text: "Not sent", tone: .danger, compact: true) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: PLSpace.s5) {
                    if let keyName {
                        PLFont.sansText(keyName, 700, 15, relativeTo: .subheadline, typeSize: typeSize)
                            .foregroundStyle(notTeamKey ? PLColor.warningSoftText : PLColor.accentSoftText)
                            .padding(.horizontal, PLSpace.s4).frame(minWidth: 34, minHeight: 28)
                            .background(notTeamKey ? PLColor.warningSoft : PLColor.accentSoft, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .accessibilityLabel(
                                keyLabel ?? (notTeamKey ? String(localized: "Key \(keyName), not the team key") : String(localized: "Key \(keyName)")))
                    }
                    if let ready {
                        ZStack {
                            Circle().fill(ready ? PLColor.ready : .clear)
                            if !ready { Circle().strokeBorder(PLColor.palette("linen-400"), lineWidth: 1.5) }
                            if ready { PLIcon(name: "check", size: 13, color: .white) }
                        }
                        .frame(width: 22, height: 22)
                        .accessibilityLabel(ready ? "Ready" : "Not ready")
                    }
                    if let library { PLScaledLibraryTile(mark: library, size: 22) }
                }
            }
        }
        .padding(.horizontal, PLSpace.s6).padding(.vertical, PLSpace.s5)
        .frame(minHeight: 64)
        .contentShape(Rectangle())
        if let action {
            Button(action: action) { row }.buttonStyle(PLRowPressStyle())
        } else {
            row
        }
    }
}

/// A person's own progress mark on a song row (PLS-975), as the row draws it: the app's `SongProgress` names the mark and its tone (Learning
/// neutral, Can play the accent's soft fill, By heart the accent fill). The share extension compiles this file without the app's model.
struct PLProgressLabel: Hashable {
    let title: String
    let tone: PLBadgeTone
}

struct PLProgressBadge: View {
    let progress: PLProgressLabel

    var body: some View {
        PLBadge(text: progress.title, tone: progress.tone, compact: true)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "Your progress, \(progress.title)"))
            .accessibilityIdentifier("song-progress-badge")
    }
}
