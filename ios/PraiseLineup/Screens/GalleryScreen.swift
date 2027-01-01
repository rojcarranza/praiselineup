import ChordKit
import SwiftUI

enum GalleryGroup: String, CaseIterable, Identifiable, Hashable {
    case foundations, core, forms, lists, navigation, music, feedback, feed
    var id: String { rawValue }
    var title: String {
        switch self {
        case .foundations: "Colours and type"
        case .core: "Core"
        case .forms: "Forms"
        case .lists: "Lists"
        case .navigation: "Navigation"
        case .music: "Music"
        case .feedback: "Feedback"
        case .feed: "Feed"
        }
    }
    var summary: String {
        switch self {
        case .foundations: "Evergreen, Volt, Shout, Linen, Night and Dawn; Newsreader, Figtree and JetBrains Mono"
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
            PLListGroup(footer: "27 components in seven groups, each shown in light and dark.") {
                ForEach(GalleryGroup.allCases) { g in
                    NavigationLink(value: PageRoute.settings(.group(g))) {
                        PLListRow(title: g.title, subtitle: g.summary, accessory: .chevron)
                    }
                    .buttonStyle(PLRowPressStyle())
                }
            }
            .padding(.top, PLSpace.s4)
        }
        .plScreenBackground()
        .navigationTitle("Design system")
        .navigationBarTitleDisplayMode(.large)
    }
}

struct GalleryGroupScreen: View {
    let group: GalleryGroup

    var body: some View {
        ScrollView {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: PLSpace.s6) { panels }.frame(minWidth: 760)
                VStack(spacing: PLSpace.s6) { panels }
            }
            .padding(PLLayout.screenMargin)
        }
        .plScreenBackground(takesTyping: true)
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
        VStack(alignment: .leading, spacing: PLSpace.s6) {
            Text(scheme == .dark ? "Dark" : "Light").plText(.overline, color: PLColor.textSecondary).accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(PLSpace.s6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PLColor.bgApp, in: RoundedRectangle(cornerRadius: PLRadius.xl, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: PLRadius.xl, style: .continuous).strokeBorder(PLColor.borderSubtle))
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

@MainActor private func label(_ text: String) -> some View { Text(text).plText(.overline, color: PLColor.textSecondary) }

struct FoundationsGallery: View {
    private static let ramps = ["green", "sprout", "linen", "night", "dawn"]

    var body: some View {
        VStack(alignment: .leading, spacing: PLSpace.s5) {
            ForEach(Self.ramps, id: \.self) { ramp in
                label(ramp.capitalized)
                let names = DesignTokens.palette.keys.filter { $0.hasPrefix(ramp + "-") }
                    .sorted { (Int($0.split(separator: "-")[1]) ?? 0) < (Int($1.split(separator: "-")[1]) ?? 0) }
                HStack(spacing: 2) {
                    ForEach(names, id: \.self) { n in
                        Rectangle().fill(PLColor.palette(n)).frame(height: 28).accessibilityHidden(true)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: PLRadius.xs, style: .continuous))
            }
            label("Text styles")
            ForEach(PLText.allCases, id: \.self) { style in
                Text(style == .overline ? "Sunday 1 November" : "PraiseLineup").plText(style)
            }
        }
    }
}

struct CoreGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: PLSpace.s6) {
            label("Button")
            HStack(spacing: PLSpace.s4) {
                PLButton(title: "Mark ready", icon: "check")
                PLButton(title: "Tinted", variant: .tinted)
            }
            HStack(spacing: PLSpace.s4) {
                PLButton(title: "Secondary", variant: .secondary)
                PLButton(title: "Plain", variant: .plain)
            }
            HStack(spacing: PLSpace.s4) {
                PLButton(title: "Delete", variant: .destructive, size: .sm)
                PLButton(title: "Disabled").disabled(true)
            }
            PLButton(title: "Start stage mode", size: .lg, iconRight: "chevron-right", full: true)
            label("IconButton")
            HStack(spacing: PLSpace.s5) {
                PLIconButton(icon: "play", variant: .filled, label: "Play")
                PLIconButton(icon: "bell", variant: .tinted, label: "Notifications")
                PLIconButton(icon: "settings", variant: .secondary, label: "Settings")
                PLIconButton(icon: "plus", variant: .glass, label: "Add")
                PLIconButton(icon: "type", label: "Display", active: true)
            }
            label("Badge")
            HStack(spacing: PLSpace.s4) {
                PLBadge(text: "Neutral")
                PLBadge(text: "Accent", tone: .accent)
                PLBadge(text: "Solid", tone: .solid)
            }
            HStack(spacing: PLSpace.s4) {
                PLBadge(text: "Songbook", tone: .starter, icon: "file-music")
                PLBadge(text: "Not team key", tone: .warning, icon: "info")
                PLBadge(text: "Reported", tone: .danger)
            }
            label("Card")
            PLCard { Text("Elevated card on linen.").plText(.body) }
            PLCard(variant: .tint) { Text("Tint card, for notes like the capo explanation.").plText(.body) }
            PLCard(variant: .outline) { Text("Outline card.").plText(.body) }
            PLCard(outlined: true) { Text("Pinned announcements carry a dawn-gold outline.").plText(.body) }
            label("Avatar")
            HStack(spacing: PLSpace.s5) {
                PLAvatar(name: "Anna Visser", size: 44)
                PLAvatar(name: "Daniel Mensah", size: 44, ready: true)
                PLAvatar(name: "Ruth Bakker", size: 32)
                PLAvatar(name: "Mark de Vries", size: 32)
                PLAvatar(name: "Esther Smit", size: 32)
            }
            label("Icons")
            HStack(spacing: PLSpace.s6) {
                ForEach(["house", "library-big", "audio-lines", "users", "metronome", "guitar"], id: \.self) {
                    PLIcon(name: $0, size: 24, color: PLColor.textPrimary)
                }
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
        VStack(alignment: .leading, spacing: PLSpace.s6) {
            label("Switch")
            HStack(spacing: PLSpace.s6) {
                PLSwitch(isOn: $on, label: "Add my services to Calendar")
                PLSwitch(isOn: $off, label: "Notifications")
            }
            label("SegmentedControl")
            PLSegmentedControl(["Chords", "Drums", "Vocals"], selection: $part)
            label("TextField")
            PLTextField(label: "Song title", placeholder: "Title", text: $title, helper: "Shown in the Library")
            PLTextField(label: "Artist", placeholder: "Who wrote it", text: $empty)
            PLTextField(label: "Key", placeholder: "Key", text: $bad, error: "Use a key such as G or B♭")
            PLTextField(label: "ChordPro", placeholder: "Paste ChordPro", text: $chordPro, mono: true, multiline: true, rows: 3)
            label("SearchField")
            PLSearchField(text: $search, placeholder: "Search songs")
            label("Stepper")
            PLStepper(value: $tempo, unit: "BPM", caption: "Team tempo", range: 40...220)
        }
    }
}

struct ListsGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: PLSpace.s6) {
            label("ListGroup and ListRow")
            PLListGroup(header: "Sunday", footer: "Shown in your calendar.", inset: false, separatorInset: 58) {
                PLListRow(icon: "calendar", tile: .dawn, title: "Add my services", detail: "On", accessory: .chevron)
                PLListRow(icon: "bell", tile: .red, title: "Notifications", accessory: .chevron)
                PLListRow(title: "Pick a key", subtitle: "Used on every song", accessory: .check)
                PLListRow(title: "Delete my account", destructive: true)
            }
            label("SongRow")
            PLListGroup(inset: false, separatorInset: 48) {
                PLSongRow(index: 1, title: "Come Thou Fount", artist: "Robert Robinson", keyName: "G", tempo: 90, time: "3/4", starter: true, ready: true)
                PLSongRow(index: 2, title: "Be Thou My Vision", artist: "Traditional Irish", keyName: "D", tempo: 84, time: "3/4", ready: false)
                PLSongRow(index: 3, title: "Holy, Holy, Holy", keyName: "B♭", tempo: 96, time: "4/4", notTeamKey: true)
            }
        }
    }
}

struct NavigationGallery: View {
    @State private var tab = "sunday"
    @State private var showSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: PLSpace.s6) {
            label("NavBar")
            VStack(spacing: 0) {
                PLNavBar(title: "This Sunday", eyebrow: "Sunday 1 November") { PLAvatar(name: "Anna Visser", size: 32) }
                PLNavBar(title: "Come Thou Fount", large: false, backLabel: "This Sunday", onBack: {}) { PLIconButton(icon: "ellipsis", label: "More") }
            }
            .background(PLColor.bgApp)
            label("TabBar")
            PLTabBar(
                tabs: [
                    PLTabItem(id: "sunday", label: "Home", icon: "house"), PLTabItem(id: "library", label: "Library", icon: "library-big"),
                    PLTabItem(id: "tools", label: "Tools", icon: "audio-lines"), PLTabItem(id: "team", label: "Groups", icon: "users", badge: 2),
                ], selection: $tab)
            label("Sheet")
            PLButton(title: "Open the Key sheet", variant: .tinted) { showSheet = true }
            PLCard(variant: .outline, padding: 0) {
                PLSheetContent(title: "Add song", onClose: {}) {
                    Text("Import a chord sheet, or write or combine a song.").plText(.body)
                } footer: {
                    PLButton(title: "Add", full: true)
                }
                .frame(height: 220).clipShape(RoundedRectangle(cornerRadius: PLRadius.sheet, style: .continuous))
            }
        }
        .plSheet(isPresented: $showSheet) {
            PLSheetContent(title: "Key", onClose: { showSheet = false }) { Text("Choose the key the team plays in.").plText(.body) }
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
        VStack(alignment: .leading, spacing: PLSpace.s6) {
            label("ChordChart")
            PLCard { PLChordChart(sections: GallerySamples.hymn, size: 18) }
            PLCard {
                PLChordChart(
                    sections: Array(GallerySamples.hymn.prefix(1)), display: ChordDisplay(writtenKey: "G", key: "A"), credits: ["Key of A · stage mode"])
            }
            label("ChordDiagram")
            HStack(spacing: PLSpace.s6) {
                PLChordDiagram(name: "C", frets: [-1, 3, 2, 0, 1, 0], fingers: [0, 3, 2, 0, 1, 0], width: 150)
                PLChordDiagram(name: "F", frets: [1, 3, 3, 2, 1, 1], fingers: [1, 3, 4, 2, 1, 1], width: 150)
            }
            label("KeyPicker")
            PLKeyPicker(value: $key, original: "G")
            label("BeatLights and ReadyCheck")
            HStack(spacing: PLSpace.s6) {
                PLBeatLights(beats: 4, current: 0)
                PLBeatLights(beats: 3, current: 1)
            }
            HStack(spacing: PLSpace.s4) {
                PLReadyCheck(ready: $ready)
                PLReadyCheck(ready: $notReady, showsLabel: false)
            }
            label("MetronomeBar")
            PLMetronomeBar(bpm: $bpm, teamBpm: 72, time: "3/4", playing: true, beat: 1, autoScroll: true, onTap: {}, onAutoScroll: {})
            label("TempoPanel")
            PLTempoPanel(
                title: "Come Thou Fount", feel: "Brushes verse 1, sticks from the chorus", bpm: $drumBpm, teamBpm: 90, time: "3/4", subdivision: "8ths",
                countIn: 1,
                playing: true, beat: 1, nextLabel: "Be Thou My Vision · 84 · 3/4", onTap: {}, onPrev: {}, onNext: {})
            PLTempoPanel(
                title: "Holy, Holy, Holy", bpm: $lockedBpm, teamBpm: 92, time: "4/4", subdivision: "8ths", countIn: 1, locked: true,
                nextLabel: "Come Thou Fount · 90 · 3/4", onNext: {}, showsPrev: false)
        }
    }
}

struct FeedbackGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: PLSpace.s6) {
            label("Banner")
            PLBanner(tone: .announcement, title: "Rehearsal moved", message: "Thursday at 19:30 in the hall.", onClose: {})
            PLBanner(tone: .info, title: "Capo 2", message: "Play G shapes, sounds in A.")
            PLBanner(tone: .offline, title: "Offline", message: "Showing the setlist saved on this iPhone.")
            PLBanner(tone: .scheduled, title: "You're on Sunday", message: "Chords, 1 November.")
            PLBanner(tone: .unscheduled, title: "Not scheduled", message: "Anna has not added you yet.")
            PLBanner(tone: .danger, title: "Could not save", message: "Try again when you're back online.")
            label("ProgressRing")
            HStack(spacing: PLSpace.s6) {
                PLProgressRing(value: 3, total: 5)
                PLProgressRing(value: 5, total: 5, size: 64, stroke: 6)
                PLProgressRing(value: 0, total: 5)
            }
        }
    }
}

struct FeedGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: PLSpace.s6) {
            label("PostCard")
            PLPostCard(
                kind: .announcement, author: "Anna Visser", role: "Leader", time: "2 h ago", title: "Rehearsal moved to Thursday",
                body_: "We meet at 19:30 in the hall. Bring your charts.", pinned: true
            ) { PLPostMoreButton() }
            PLPostCard(
                kind: .post, author: "Ruth Bakker", role: "Vocals", time: "Yesterday", title: "Morning light", body_: "Sing to the Lord a new song.",
                verse: "“Let everything that has breath praise the Lord.” Psalm 150:6"
            ) {}
            PLPostCard(kind: .post, author: "Daniel Mensah", role: "Drums", time: "Mon", body_: "Please pray for my dad's surgery on Friday.") {}
        }
    }
}
