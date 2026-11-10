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
            JBListGroup(footer: "27 components in seven groups, each shown in light and dark.") {
                ForEach(GalleryGroup.allCases) { g in
                    NavigationLink(value: SettingsRoute.group(g)) {
                        JBListRow(title: g.title, subtitle: g.summary, accessory: .chevron)
                    }
                    .buttonStyle(JBRowPressStyle())
                }
            }
            .padding(.top, JBSpace.s4)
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
                HStack(alignment: .top, spacing: JBSpace.s6) { panels }.frame(minWidth: 760)
                VStack(spacing: JBSpace.s6) { panels }
            }
            .padding(JBLayout.screenMargin)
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
        VStack(alignment: .leading, spacing: JBSpace.s6) {
            Text(scheme == .dark ? "Dark" : "Light").peText(.overline, color: JBColor.textSecondary).accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(JBSpace.s6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(JBColor.bgApp, in: RoundedRectangle(cornerRadius: JBRadius.xl, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: JBRadius.xl, style: .continuous).strokeBorder(JBColor.borderSubtle))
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

@MainActor private func label(_ text: String) -> some View { Text(text).peText(.overline, color: JBColor.textSecondary) }

struct FoundationsGallery: View {
    private static let ramps = ["green", "sprout", "linen", "night", "dawn"]

    var body: some View {
        VStack(alignment: .leading, spacing: JBSpace.s5) {
            ForEach(Self.ramps, id: \.self) { ramp in
                label(ramp.capitalized)
                let names = DesignTokens.palette.keys.filter { $0.hasPrefix(ramp + "-") }
                    .sorted { (Int($0.split(separator: "-")[1]) ?? 0) < (Int($1.split(separator: "-")[1]) ?? 0) }
                HStack(spacing: 2) {
                    ForEach(names, id: \.self) { n in
                        Rectangle().fill(JBColor.palette(n)).frame(height: 28).accessibilityHidden(true)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: JBRadius.xs, style: .continuous))
            }
            label("Text styles")
            ForEach(JBText.allCases, id: \.self) { style in
                Text(style == .overline ? "Sunday 1 November" : "Jubal").peText(style)
            }
        }
    }
}

struct CoreGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: JBSpace.s6) {
            label("Button")
            HStack(spacing: JBSpace.s4) { JBButton(title: "Mark ready", icon: "check"); JBButton(title: "Tinted", variant: .tinted) }
            HStack(spacing: JBSpace.s4) { JBButton(title: "Secondary", variant: .secondary); JBButton(title: "Plain", variant: .plain) }
            HStack(spacing: JBSpace.s4) { JBButton(title: "Delete", variant: .destructive, size: .sm); JBButton(title: "Disabled").disabled(true) }
            JBButton(title: "Start stage mode", size: .lg, iconRight: "chevron-right", full: true)
            label("IconButton")
            HStack(spacing: JBSpace.s5) {
                JBIconButton(icon: "play", variant: .filled, label: "Play")
                JBIconButton(icon: "bell", variant: .tinted, label: "Notifications")
                JBIconButton(icon: "settings", variant: .secondary, label: "Settings")
                JBIconButton(icon: "plus", variant: .glass, label: "Add")
                JBIconButton(icon: "type", label: "Display", active: true)
            }
            label("Badge")
            HStack(spacing: JBSpace.s4) {
                JBBadge(text: "Neutral"); JBBadge(text: "Accent", tone: .accent); JBBadge(text: "Solid", tone: .solid)
            }
            HStack(spacing: JBSpace.s4) {
                JBBadge(text: "Starter", tone: .starter); JBBadge(text: "Not team key", tone: .warning, icon: "info"); JBBadge(text: "Reported", tone: .danger)
            }
            label("Card")
            JBCard { Text("Elevated card on linen.").peText(.body) }
            JBCard(variant: .tint) { Text("Tint card, for notes like the capo explanation.").peText(.body) }
            JBCard(variant: .outline) { Text("Outline card.").peText(.body) }
            JBCard(outlined: true) { Text("Pinned announcements carry a dawn-gold outline.").peText(.body) }
            label("Avatar")
            HStack(spacing: JBSpace.s5) {
                JBAvatar(name: "Anna Visser", size: 44); JBAvatar(name: "Daniel Mensah", size: 44, ready: true)
                JBAvatar(name: "Ruth Bakker", size: 32); JBAvatar(name: "Mark de Vries", size: 32); JBAvatar(name: "Esther Smit", size: 32)
            }
            label("Icons")
            HStack(spacing: JBSpace.s6) {
                ForEach(["sun", "library-big", "audio-lines", "users", "metronome", "guitar"], id: \.self) { JBIcon(name: $0, size: 24, color: JBColor.textPrimary) }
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
        VStack(alignment: .leading, spacing: JBSpace.s6) {
            label("Switch")
            HStack(spacing: JBSpace.s6) { JBSwitch(isOn: $on, label: "Add my services to Calendar"); JBSwitch(isOn: $off, label: "Notifications") }
            label("SegmentedControl")
            JBSegmentedControl(["Chords", "Drums", "Vocals"], selection: $part)
            label("TextField")
            JBTextField(label: "Song title", placeholder: "Title", text: $title, helper: "Shown in the Library")
            JBTextField(label: "Artist", placeholder: "Who wrote it", text: $empty)
            JBTextField(label: "Key", placeholder: "Key", text: $bad, error: "Use a key such as G or B♭")
            JBTextField(label: "ChordPro", placeholder: "Paste ChordPro", text: $chordPro, mono: true, multiline: true, rows: 3)
            label("SearchField")
            JBSearchField(text: $search, placeholder: "Search songs")
            label("Stepper")
            JBStepper(value: $tempo, unit: "BPM", caption: "Team tempo", range: 40...220)
        }
    }
}

struct ListsGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: JBSpace.s6) {
            label("ListGroup and ListRow")
            JBListGroup(header: "Sunday", footer: "Shown in your calendar.", inset: false, separatorInset: 58) {
                JBListRow(icon: "calendar", tile: .dawn, title: "Add my services", detail: "On", accessory: .chevron)
                JBListRow(icon: "bell", tile: .red, title: "Notifications", accessory: .chevron)
                JBListRow(title: "Pick a key", subtitle: "Used on every song", accessory: .check)
                JBListRow(title: "Delete my account", destructive: true)
            }
            label("SongRow")
            JBListGroup(inset: false, separatorInset: 48) {
                JBSongRow(index: 1, title: "Come Thou Fount", artist: "Robert Robinson", keyName: "G", tempo: 90, time: "3/4", starter: true, ready: true)
                JBSongRow(index: 2, title: "Be Thou My Vision", artist: "Traditional Irish", keyName: "D", tempo: 84, time: "3/4", ready: false)
                JBSongRow(index: 3, title: "Holy, Holy, Holy", keyName: "B♭", tempo: 96, time: "4/4", notTeamKey: true)
            }
        }
    }
}

struct NavigationGallery: View {
    @State private var tab = "sunday"
    @State private var showSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: JBSpace.s6) {
            label("NavBar")
            VStack(spacing: 0) {
                JBNavBar(title: "This Sunday", eyebrow: "Sunday 1 November") { JBAvatar(name: "Anna Visser", size: 32) }
                JBNavBar(title: "Come Thou Fount", large: false, backLabel: "Sunday", onBack: {}) { JBIconButton(icon: "ellipsis", label: "More") }
            }
            .background(JBColor.bgApp)
            label("TabBar")
            JBTabBar(tabs: [JBTabItem(id: "sunday", label: "Sunday", icon: "sun"), JBTabItem(id: "library", label: "Library", icon: "library-big"),
                            JBTabItem(id: "tools", label: "Tools", icon: "audio-lines"), JBTabItem(id: "team", label: "Team", icon: "users", badge: 2)], selection: $tab)
            label("Sheet")
            JBButton(title: "Open the Key sheet", variant: .tinted) { showSheet = true }
            JBCard(variant: .outline, padding: 0) {
                JBSheetContent(title: "Add song", onClose: {}) {
                    Text("Paste chords and lyrics, type ChordPro, import song files, or combine two songs.").peText(.body)
                } footer: { JBButton(title: "Add", full: true) }
                    .frame(height: 220).clipShape(RoundedRectangle(cornerRadius: JBRadius.sheet, style: .continuous))
            }
        }
        .peSheet(isPresented: $showSheet) {
            JBSheetContent(title: "Key", onClose: { showSheet = false }) { Text("Choose the key the team plays in.").peText(.body) }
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
        VStack(alignment: .leading, spacing: JBSpace.s6) {
            label("ChordChart")
            JBCard { JBChordChart(sections: GallerySamples.hymn, size: 18) }
            JBCard { JBChordChart(sections: Array(GallerySamples.hymn.prefix(1)), display: ChordDisplay(writtenKey: "G", key: "A"), credits: ["Key of A · stage mode"]) }
            label("ChordDiagram")
            HStack(spacing: JBSpace.s6) {
                JBChordDiagram(name: "C", frets: [-1, 3, 2, 0, 1, 0], fingers: [0, 3, 2, 0, 1, 0], width: 110)
                JBChordDiagram(name: "F", frets: [1, 3, 3, 2, 1, 1], fingers: [1, 3, 4, 2, 1, 1], barre: (1, 0, 5), width: 110)
            }
            label("KeyPicker")
            JBKeyPicker(value: $key, original: "G")
            label("BeatLights and ReadyCheck")
            HStack(spacing: JBSpace.s6) { JBBeatLights(beats: 4, current: 0); JBBeatLights(beats: 3, current: 1) }
            HStack(spacing: JBSpace.s4) { JBReadyCheck(ready: $ready); JBReadyCheck(ready: $notReady, showsLabel: false) }
            label("MetronomeBar")
            JBMetronomeBar(bpm: $bpm, teamBpm: 72, time: "3/4", playing: true, beat: 1, autoScroll: true, onTap: {}, onAutoScroll: {})
            label("TempoPanel")
            JBTempoPanel(title: "Come Thou Fount", feel: "Brushes verse 1, sticks from the chorus", bpm: $drumBpm, teamBpm: 90, time: "3/4", subdivision: "8ths", countIn: 1,
                         playing: true, beat: 1, nextLabel: "Be Thou My Vision · 84 · 3/4", onTap: {}, onPrev: {}, onNext: {})
            JBTempoPanel(title: "Holy, Holy, Holy", bpm: $lockedBpm, teamBpm: 92, time: "4/4", subdivision: "8ths", countIn: 1, locked: true,
                         nextLabel: "Come Thou Fount · 90 · 3/4", onNext: {}, showsPrev: false)
        }
    }
}

struct FeedbackGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: JBSpace.s6) {
            label("Banner")
            JBBanner(tone: .announcement, title: "Rehearsal moved", message: "Thursday at 19:30 in the hall.", onClose: {})
            JBBanner(tone: .info, title: "Capo 2", message: "Play G shapes, sounds in A.")
            JBBanner(tone: .offline, title: "Offline", message: "Showing the setlist saved on this iPhone.")
            JBBanner(tone: .scheduled, title: "You're on Sunday", message: "Chords, 1 November.")
            JBBanner(tone: .unscheduled, title: "Not scheduled", message: "Anna has not added you yet.")
            JBBanner(tone: .danger, title: "Could not save", message: "Try again when you're back online.")
            label("ProgressRing")
            HStack(spacing: JBSpace.s6) { JBProgressRing(value: 3, total: 5); JBProgressRing(value: 5, total: 5, size: 64, stroke: 6); JBProgressRing(value: 0, total: 5) }
        }
    }
}

struct FeedGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: JBSpace.s6) {
            label("PostCard")
            JBPostCard(kind: .announcement, author: "Anna Visser", role: "Leader", time: "2 h ago", title: "Rehearsal moved to Thursday", body_: "We meet at 19:30 in the hall. Bring your charts.", pinned: true, onMenu: {})
            JBPostCard(kind: .post, author: "Ruth Bakker", role: "Vocals", time: "Yesterday", title: "Morning light", body_: "Sing to the Lord a new song.", verse: "“Let everything that has breath praise the Lord.” Psalm 150:6")
            JBPostCard(kind: .post, author: "Daniel Mensah", role: "Drums", time: "Mon", body_: "Please pray for my dad's surgery on Friday.")
        }
    }
}
