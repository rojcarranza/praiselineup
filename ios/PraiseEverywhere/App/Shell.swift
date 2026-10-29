import SwiftUI

struct PhoneShell: View {
    @Binding var section: AppSection
    @Binding var settingsPath: [SettingsRoute]
    @Binding var libraryPath: [LibraryRoute]

    var body: some View {
        TabView(selection: $section) {
            ForEach(AppSection.tabs) { s in
                Tab(s.title, systemImage: PEIcon.symbols[s.icon] ?? s.icon, value: s) {
                    if s == .library {
                        NavigationStack(path: $libraryPath) {
                            LibraryScreen { libraryPath.append($0) }
                                .navigationDestination(for: LibraryRoute.self) { route in
                                    switch route {
                                    case .song(let id): SongScreen(songID: id)
                                    case .combine: CombineScreen(onSaved: { libraryPath = [.song($0.id)] })
                                    case .importReview(let review): ImportReviewScreen(review: review, onSaved: { _ in libraryPath = [] })
                                    }
                                }
                        }
                    } else if s == .sunday {
                        NavigationStack(path: $settingsPath) {
                            PlaceholderScreen(section: s)
                                .toolbar {
                                    ToolbarItem(placement: .topBarTrailing) {
                                        NavigationLink(value: SettingsRoute.root) { ToolbarAvatar(name: "Anna Visser") }
                                            .accessibilityLabel("Settings, Anna Visser")
                                    }
                                }
                                .navigationDestination(for: SettingsRoute.self) { SettingsRoute.destination($0) }
                        }
                    } else {
                        NavigationStack { PlaceholderScreen(section: s) }
                    }
                }
            }
        }
        .onAppear {
            // Settings is behind the avatar on iPhone, so a launch route to it opens it from Sunday.
            if section == .settings { section = .sunday; settingsPath.insert(.root, at: 0) }
        }
    }
}

struct PadShell: View {
    @Binding var section: AppSection
    @Binding var settingsPath: [SettingsRoute]
    @Binding var libraryPath: [LibraryRoute]
    @State private var libraryColumns: NavigationSplitViewVisibility = .all

    /// Full screen chart hides the sidebar and the song list (design: focus).
    private var focus: Binding<Bool> {
        Binding(get: { libraryColumns == .detailOnly }, set: { libraryColumns = $0 ? .detailOnly : .all })
    }

    var body: some View {
        if section == .library {
            NavigationSplitView(columnVisibility: $libraryColumns) {
                PadSidebar(section: $section)
            } content: {
                LibraryScreen(selection: libraryPath.first.flatMap { if case .song(let id) = $0 { id } else { nil } }) { libraryPath = [$0] }
                    .navigationSplitViewColumnWidth(min: 320, ideal: 372)
            } detail: {
                NavigationStack {
                    switch libraryPath.first {
                    case .song(let id): SongScreen(songID: id, focus: focus).id(id)
                    case .combine: CombineScreen(onSaved: { libraryPath = [.song($0.id)] })
                    case .importReview(let review): ImportReviewScreen(review: review, onSaved: { _ in libraryPath = [] })
                    case nil:
                        ContentUnavailableView { Label("Choose a song", systemImage: "music.note.list") } description: { Text("Pick a song from the list to see its chart.") }
                            .background(PEColor.surfaceCard)
                    }
                }
            }
            .navigationSplitViewStyle(.balanced)
        } else {
            NavigationSplitView {
                PadSidebar(section: $section)
            } detail: {
                NavigationStack(path: section == .settings ? $settingsPath : .constant([])) {
                    if section == .settings { SettingsScreen() } else { PlaceholderScreen(section: section) }
                }
                .navigationDestination(for: SettingsRoute.self) { SettingsRoute.destination($0) }
                .id(section)
            }
            .navigationSplitViewStyle(.balanced)
        }
    }
}

struct PadSidebar: View {
    @Binding var section: AppSection
    @Environment(\.colorScheme) private var scheme

    var body: some View {
            List(selection: Binding<AppSection?>(get: { section }, set: { if let s = $0 { section = s } })) {
                Image(scheme == .dark ? "LogoReversed" : "Logo").resizable().scaledToFit().frame(width: 150)
                    .accessibilityLabel("Praise Everywhere").listRowBackground(Color.clear).listRowSeparator(.hidden).padding(.bottom, PESpace.s4)
                ForEach(AppSection.allCases) { s in
                    Label { Text(s.title).peText(.body) } icon: { PEIcon(name: s.icon, size: 20) }
                        .tag(s).frame(minHeight: PELayout.hitMin)
                        .listRowBackground(section == s ? PEColor.accent.opacity(0.0) : Color.clear)
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .background(PEColor.surfaceSunken)
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    PEAvatar(name: "Anna Visser", size: 34)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Anna Visser").font(PEFont.sans(600, 14, relativeTo: .subheadline)).foregroundStyle(PEColor.textPrimary)
                        Text("Riverside Church · Leader").peText(.caption, color: PEColor.textSecondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(PESpace.s5).background(PEColor.surfaceCard, in: RoundedRectangle(cornerRadius: PERadius.md, style: .continuous))
                .padding(PESpace.s5)
                .accessibilityElement(children: .combine)
            }
            .navigationSplitViewColumnWidth(236)
    }
}

/// Stands in for each tab until its own piece is built.
struct PlaceholderScreen: View {
    let section: AppSection

    private var copy: (eyebrow: String?, message: String) {
        switch section {
        case .sunday: ("Sunday 1 November", "This Sunday's lineup, ready progress and stage mode arrive in a later build.")
        case .library: (nil, "Your songs, search and filters arrive in a later build.")
        case .tools: (nil, "The tuner, metronome and own-audio player arrive in a later build.")
        case .team: (nil, "The team feed, schedule and members arrive in a later build.")
        case .settings: (nil, "")
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PESpace.s6) {
                if let eyebrow = copy.eyebrow { Text(eyebrow).peText(.overline, color: PEColor.accent) }
                PECard(variant: .tint) {
                    HStack(alignment: .top, spacing: PESpace.s5) {
                        PEIcon(name: section.icon, size: 22, color: PEColor.accentSoftText)
                        Text(copy.message).peText(.body)
                    }
                }
                PEBanner(tone: .offline, title: "Offline", message: "Showing what is saved on this device.")
            }
            .padding(.horizontal, PELayout.screenMargin)
        }
        .background(PEColor.bgApp)
        .navigationTitle(section == .sunday ? "This Sunday" : section.title)
    }
}

/// The avatar as a picture, for the navigation bar, whose text the system does not scale with Dynamic Type.
struct ToolbarAvatar: View {
    let name: String
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let renderer = ImageRenderer(content: PEAvatar(name: name, size: 32))
        let _ = renderer.scale = displayScale
        if let image = renderer.uiImage {
            Image(uiImage: image).renderingMode(.original).accessibilityHidden(true)
        }
    }
}
