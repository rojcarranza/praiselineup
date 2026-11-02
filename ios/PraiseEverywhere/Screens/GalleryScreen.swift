import SwiftUI

enum GalleryGroup: String, CaseIterable, Identifiable, Hashable {
    case foundations, core, forms, lists, navigation, music, feedback, feed
    var id: String { rawValue }
    var title: String {
        switch self {
        case .foundations: "Colours and type"
        case .core: "Core"; case .forms: "Forms"; case .lists: "Lists"; case .navigation: "Navigation"
        case .music: "Music"; case .feedback: "Feedback"; case .feed: "Feed"
        }
    }
    var summary: String {
        switch self {
        case .foundations: "Evergreen, Volt, Shout, Linen, Night and Dawn; Bricolage Grotesque, Figtree and JetBrains Mono"
        case .core: "Icon, Button, IconButton, Badge, Card, Avatar"
        case .forms: "Switch, SegmentedControl, TextField, SearchField, Stepper"
        case .lists: "ListGroup, ListRow, SongRow"
        case .navigation: "NavBar, TabBar, Sheet"
        case .music: "ChordChart, ChordDiagram, KeyPicker, BeatLights, MetronomeBar, TempoPanel, ReadyCheck"
        case .feedback: "Banner, ProgressRing"
        case .feed: "PostCard"
        }
    }
}

struct GalleryScreen: View {
    var body: some View {
        ScrollView {
            PEListGroup(footer: "27 components in seven groups, each shown in light and dark.") {
                ForEach(GalleryGroup.allCases) { g in
                    NavigationLink(value: SettingsRoute.group(g)) {
                        PEListRow(title: g.title, subtitle: g.summary, accessory: .chevron)
                    }
                    .buttonStyle(PERowPressStyle())
                }
            }
            .padding(.top, PESpace.s4)
        }
        .peScreenBackground()
        .navigationTitle("Design system")
        .navigationBarTitleDisplayMode(.large)
    }
}

struct GalleryGroupScreen: View {
    let group: GalleryGroup

    var body: some View {
        ScrollView {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: PESpace.s6) { panels }.frame(minWidth: 760)
                VStack(spacing: PESpace.s6) { panels }
            }
            .padding(PELayout.screenMargin)
        }
        .peScreenBackground(takesTyping: true)
        .navigationTitle(group.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private var panels: some View {
        GalleryPanel(scheme: .light) { GalleryContent(group: group) }
        GalleryPanel(scheme: .dark) { GalleryContent(group: group) }
    }
}

/// One theme's panel: the group's components on that theme's app background.
struct GalleryPanel<Content: View>: View {
    let scheme: ColorScheme
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: PESpace.s6) {
            Text(scheme == .dark ? "Dark" : "Light").peText(.overline, color: PEColor.textSecondary).accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(PESpace.s6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PEColor.bgApp, in: RoundedRectangle(cornerRadius: PERadius.xl, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: PERadius.xl, style: .continuous).strokeBorder(PEColor.borderSubtle))
        .environment(\.colorScheme, scheme)
    }
}

struct GalleryContent: View {
    let group: GalleryGroup

    var body: some View {
        switch group {
        case .foundations: FoundationsGallery()
        case .core: CoreGallery()
        case .forms: FormsGallery()
        case .lists: ListsGallery()
        case .navigation: NavigationGallery()
        case .music: MusicGallery()
        case .feedback: FeedbackGallery()
        case .feed: FeedGallery()
        }
    }
}

private func label(_ text: String) -> some View { Text(text).peText(.overline, color: PEColor.textSecondary) }

struct FoundationsGallery: View {
    private static let ramps = ["green", "sprout", "linen", "night", "dawn"]

    var body: some View {
        VStack(alignment: .leading, spacing: PESpace.s5) {
            ForEach(Self.ramps, id: \.self) { ramp in
                label(ramp.capitalized)
                let names = DesignTokens.palette.keys.filter { $0.hasPrefix(ramp + "-") }
                    .sorted { (Int($0.split(separator: "-")[1]) ?? 0) < (Int($1.split(separator: "-")[1]) ?? 0) }
                HStack(spacing: 2) {
                    ForEach(names, id: \.self) { n in
                        Rectangle().fill(PEColor.palette(n)).frame(height: 28).accessibilityHidden(true)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: PERadius.xs, style: .continuous))
            }
            label("Text styles")
            ForEach(PEText.allCases, id: \.self) { style in
                Text(style == .overline ? "Sunday 1 November" : "Play Skillfully").peText(style)
            }
        }
    }
}

struct CoreGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: PESpace.s6) {
            label("Button")
            HStack(spacing: PESpace.s4) { PEButton(title: "Mark ready", icon: "check"); PEButton(title: "Tinted", variant: .tinted) }
            HStack(spacing: PESpace.s4) { PEButton(title: "Secondary", variant: .secondary); PEButton(title: "Plain", variant: .plain) }
            HStack(spacing: PESpace.s4) { PEButton(title: "Delete", variant: .destructive, size: .sm); PEButton(title: "Disabled").disabled(true) }
            PEButton(title: "Start stage mode", size: .lg, iconRight: "chevron-right", full: true)
            label("IconButton")
            HStack(spacing: PESpace.s5) {
                PEIconButton(icon: "play", variant: .filled, label: "Play")
                PEIconButton(icon: "bell", variant: .tinted, label: "Notifications")
                PEIconButton(icon: "settings", variant: .secondary, label: "Settings")
                PEIconButton(icon: "plus", variant: .glass, label: "Add")
                PEIconButton(icon: "type", label: "Display", active: true)
            }
            label("Badge")
            HStack(spacing: PESpace.s4) {
                PEBadge(text: "Neutral"); PEBadge(text: "Accent", tone: .accent); PEBadge(text: "Solid", tone: .solid)
            }
            HStack(spacing: PESpace.s4) {
                PEBadge(text: "Starter", tone: .starter); PEBadge(text: "Not team key", tone: .warning, icon: "info"); PEBadge(text: "Reported", tone: .danger)
            }
            label("Card")
            PECard { Text("Elevated card on linen.").peText(.body) }
            PECard(variant: .tint) { Text("Tint card, for notes like the capo explanation.").peText(.body) }
            PECard(variant: .outline) { Text("Outline card.").peText(.body) }
            PECard(outlined: true) { Text("Pinned announcements carry a dawn-gold outline.").peText(.body) }
            label("Avatar")
            HStack(spacing: PESpace.s5) {
                PEAvatar(name: "Anna Visser", size: 44); PEAvatar(name: "Daniel Mensah", size: 44, ready: true)
                PEAvatar(name: "Ruth Bakker", size: 32); PEAvatar(name: "Mark de Vries", size: 32); PEAvatar(name: "Esther Smit", size: 32)
            }
            label("Icons")
            HStack(spacing: PESpace.s6) {
                ForEach(["sun", "library-big", "audio-lines", "users", "metronome", "guitar"], id: \.self) { PEIcon(name: $0, size: 24, color: PEColor.textPrimary) }
            }
        }
    }
}

struct FormsGallery: View {
    @State private var on = true
    @State private var off = false
    @State private var part = "Chords"
    @State private var title = "Come Thou Fount"
    @State private var empty = ""
    @State private var bad = "Key of H"
    @State private var chordPro = "{title: Be Thou My Vision}\n[D]Be thou my [G]vision"
    @State private var search = ""
    @State private var tempo = 72

    var body: some View {
        VStack(alignment: .leading, spacing: PESpace.s6) {
            label("Switch")
            HStack(spacing: PESpace.s6) { PESwitch(isOn: $on, label: "Add my services to Calendar"); PESwitch(isOn: $off, label: "Notifications") }
            label("SegmentedControl")
            PESegmentedControl(["Chords", "Drums", "Vocals"], selection: $part)
            label("TextField")
            PETextField(label: "Song title", placeholder: "Title", text: $title, helper: "Shown in the Library")
            PETextField(label: "Artist", placeholder: "Who wrote it", text: $empty)
            PETextField(label: "Key", placeholder: "Key", text: $bad, error: "Use a key such as G or B♭")
            PETextField(label: "ChordPro", placeholder: "Paste ChordPro", text: $chordPro, mono: true, multiline: true, rows: 3)
            label("SearchField")
            PESearchField(text: $search, placeholder: "Search songs")
            label("Stepper")
            PEStepper(value: $tempo, unit: "BPM", caption: "Team tempo", range: 40...220)
        }
    }
}

struct ListsGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: PESpace.s6) {
            label("ListGroup and ListRow")
            PEListGroup(header: "Sunday", footer: "Shown in your calendar.", inset: false, separatorInset: 58) {
                PEListRow(icon: "calendar", iconBg: PEColor.palette("dawn-500"), title: "Add my services", detail: "On", accessory: .chevron)
                PEListRow(icon: "bell", iconBg: PEColor.palette("red-500"), title: "Notifications", accessory: .chevron)
                PEListRow(title: "Pick a key", subtitle: "Used on every song", accessory: .check)
                PEListRow(title: "Delete my account", destructive: true)
            }
            label("SongRow")
            PEListGroup(inset: false, separatorInset: 48) {
                PESongRow(index: 1, title: "Come Thou Fount", artist: "Robert Robinson", keyName: "G", tempo: 90, time: "3/4", starter: true, ready: true)
                PESongRow(index: 2, title: "Be Thou My Vision", artist: "Traditional Irish", keyName: "D", tempo: 84, time: "3/4", ready: false)
                PESongRow(index: 3, title: "Holy, Holy, Holy", keyName: "B♭", tempo: 96, time: "4/4", notTeamKey: true)
            }
        }
    }
}

struct NavigationGallery: View {
    @State private var tab = "sunday"
    @State private var showSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: PESpace.s6) {
            label("NavBar")
            VStack(spacing: 0) {
                PENavBar(title: "This Sunday", eyebrow: "Sunday 1 November") { PEAvatar(name: "Anna Visser", size: 32) }
                PENavBar(title: "Come Thou Fount", large: false, backLabel: "Sunday", onBack: {}) { PEIconButton(icon: "ellipsis", label: "More") }
            }
            .background(PEColor.bgApp)
            label("TabBar")
            PETabBar(tabs: [PETabItem(id: "sunday", label: "Sunday", icon: "sun"), PETabItem(id: "library", label: "Library", icon: "library-big"),
                            PETabItem(id: "tools", label: "Tools", icon: "audio-lines"), PETabItem(id: "team", label: "Team", icon: "users", badge: 2)], selection: $tab)
            label("Sheet")
            PEButton(title: "Open the Key sheet", variant: .tinted) { showSheet = true }
            PECard(variant: .outline, padding: 0) {
                PESheetContent(title: "Add song", onClose: {}) {
                    Text("Paste chords and lyrics, type ChordPro, import song files, or combine two songs.").peText(.body)
                } footer: { PEButton(title: "Add", full: true) }
                    .frame(height: 220).clipShape(RoundedRectangle(cornerRadius: PERadius.sheet, style: .continuous))
            }
        }
        .peSheet(isPresented: $showSheet) {
            PESheetContent(title: "Key", onClose: { showSheet = false }) { Text("Choose the key the team plays in.").peText(.body) }
        }
    }
}

struct MusicGallery: View {
    @State private var key = "A"
    @State private var bpm = 60
    @State private var drumBpm = 90
    @State private var lockedBpm = 96
    @State private var ready = true
    @State private var notReady = false
    @State private var capo = 0

    var body: some View {
        VStack(alignment: .leading, spacing: PESpace.s6) {
            label("ChordChart")
            PECard { PEChordChart(sections: GallerySamples.hymn, size: 18) }
            PECard { PEChordChart(sections: Array(GallerySamples.hymn.prefix(1)), display: ChordDisplay(writtenKey: "G", key: "A"), credits: ["Key of A · stage mode"]) }
            label("ChordDiagram")
            HStack(spacing: PESpace.s6) {
                PEChordDiagram(name: "C", frets: [-1, 3, 2, 0, 1, 0], fingers: [0, 3, 2, 0, 1, 0], width: 110)
                PEChordDiagram(name: "F", frets: [1, 3, 3, 2, 1, 1], fingers: [1, 3, 4, 2, 1, 1], barre: (1, 0, 5), width: 110)
            }
            label("KeyPicker")
            PEKeyPicker(value: $key, original: "G")
            label("BeatLights and ReadyCheck")
            HStack(spacing: PESpace.s6) { PEBeatLights(beats: 4, current: 0); PEBeatLights(beats: 3, current: 1) }
            HStack(spacing: PESpace.s4) { PEReadyCheck(ready: $ready); PEReadyCheck(ready: $notReady, showsLabel: false) }
            label("MetronomeBar")
            PEMetronomeBar(bpm: $bpm, teamBpm: 72, time: "3/4", playing: true, beat: 1, autoScroll: true, onTap: {}, onAutoScroll: {})
            label("TempoPanel")
            PETempoPanel(title: "Come Thou Fount", feel: "Brushes verse 1, sticks from the chorus", bpm: $drumBpm, teamBpm: 90, time: "3/4", subdivision: "8ths", countIn: 1,
                         playing: true, beat: 1, nextLabel: "Be Thou My Vision · 84 · 3/4", onTap: {}, onPrev: {}, onNext: {})
            PETempoPanel(title: "Holy, Holy, Holy", bpm: $lockedBpm, teamBpm: 92, time: "4/4", subdivision: "8ths", countIn: 1, locked: true,
                         nextLabel: "Come Thou Fount · 90 · 3/4", onNext: {}, showsPrev: false)
        }
    }
}

struct FeedbackGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: PESpace.s6) {
            label("Banner")
            PEBanner(tone: .announcement, title: "Rehearsal moved", message: "Thursday at 19:30 in the hall.", onClose: {})
            PEBanner(tone: .info, title: "Capo 2", message: "Play G shapes, sounds in A.")
            PEBanner(tone: .offline, title: "Offline", message: "Showing the lineup saved on this iPhone.")
            PEBanner(tone: .scheduled, title: "You're on Sunday", message: "Chords, 1 November.")
            PEBanner(tone: .unscheduled, title: "Not scheduled", message: "Anna has not added you yet.")
            PEBanner(tone: .danger, title: "Could not save", message: "Try again when you're back online.")
            label("ProgressRing")
            HStack(spacing: PESpace.s6) { PEProgressRing(value: 3, total: 5); PEProgressRing(value: 5, total: 5, size: 64, stroke: 6); PEProgressRing(value: 0, total: 5) }
        }
    }
}

struct FeedGallery: View {
    @State private var prayed = false
    @State private var other = true
    @State private var none = false

    var body: some View {
        VStack(alignment: .leading, spacing: PESpace.s6) {
            label("PostCard")
            PEPostCard(kind: .announcement, author: "Anna Visser", role: "Leader", time: "2 h ago", title: "Rehearsal moved to Thursday", body_: "We meet at 19:30 in the hall. Bring your charts.", prayed: $none, pinned: true, onMenu: {})
            PEPostCard(kind: .devotion, author: "Ruth Bakker", role: "Vocals", time: "Yesterday", title: "Morning light", body_: "Sing to the Lord a new song.", verse: "“Let everything that has breath praise the Lord.” Psalm 150:6", prayed: $none)
            PEPostCard(kind: .prayer, author: "Daniel Mensah", role: "Drums", time: "Mon", body_: "Please pray for my dad's surgery on Friday.", praying: 6, prayed: $other, expires: "Expires in 5 days")
            PEPostCard(kind: .prayer, author: "Mark de Vries", role: "Guitar", time: "Sun", body_: "Travel safety this week.", prayed: $prayed)
        }
    }
}
