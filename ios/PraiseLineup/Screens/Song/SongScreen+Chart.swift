import ChordKit
import SwiftUI

extension SongScreen {
    // MARK: Chart

    /// The song's title and details, and the badges that change how it is played. Where the width allows, all on one row, so the chart
    /// gets the height; on a narrow screen the details and the badges go under the title.
    func header(_ song: Song, _ prefs: SongPrefs) -> some View {
        let key = song.chartKey(prefs)
        let notTeam = key != song.key
        let lyricsOnly = lyricsOnly(prefs)
        // Ink drawn in another key (or capo) is hidden here, so a badge takes the person back to it in one tap.
        let other = inkShown(prefs) ? store.otherInk(song.id, key: key, capo: prefs.capo, lyricsOnly: lyricsOnly) : nil
        // A drawing the leader shared with the team says so; a teammate's shared drawing names who drew it (PLS-110).
        let mine = store.ink(song.id, key: key, capo: prefs.capo, lyricsOnly: lyricsOnly)
        let sharedMine = inkShown(prefs) && mine?.shared == true && mine?.groups.isEmpty == false
        let theirs = inkShown(prefs) ? store.sharedInk(song.id, key: key, capo: prefs.capo, lyricsOnly: lyricsOnly) : []
        let hasBadges = prefs.capo > 0 || notTeam || lyricsOnly || other != nil || sharedMine || !theirs.isEmpty
        @ViewBuilder func badges() -> some View {
            if notTeam {
                Button {
                    store.update(song.id) { $0.key = nil }
                } label: {
                    PLBadge(text: String(localized: "\(store.words.notGroupKey) · back to \(song.key)"), tone: .warning, icon: "undo-2")
                }
                .buttonStyle(PLPressStyle()).accessibilityLabel("\(store.words.notGroupKey). Back to \(song.key)")
            }
            if let other {
                // A drawing kept under a minor song's key saved as a major name ("G") was drawn on the chart in Gm, and is named so.
                let drawnIn = KeyNames.inMode(other.key, of: song.key)
                // The same key with another capo is the one other way a drawing can be out of view here.
                let drawn: (badge: String, spoken: String) =
                    drawnIn != key
                    ? (String(localized: "Drawn in \(drawnIn) · back to \(drawnIn)"), String(localized: "Drawn in \(drawnIn). Back to \(drawnIn)."))
                    : other.capo > 0
                        ? (
                            String(localized: "Drawn at capo \(other.capo) · back to capo \(other.capo)"),
                            String(localized: "Drawn at capo \(other.capo). Back to capo \(other.capo).")
                        )
                        : (String(localized: "Drawn without capo · back to no capo"), String(localized: "Drawn without capo. Back to no capo."))
                Button {
                    store.update(song.id) {
                        $0.choose(other.key, on: song)
                        $0.capo = other.capo
                    }
                } label: {
                    PLBadge(text: drawn.badge, tone: .accent, icon: "pen-tool")
                }
                .buttonStyle(PLPressStyle()).accessibilityLabel(drawn.spoken).accessibilityIdentifier("song-ink-badge")
            }
            if sharedMine {
                PLBadge(
                    text: store.words.isBand ? String(localized: "Shared with the band") : String(localized: "Shared with the team"), tone: .accent,
                    icon: "users"
                ).accessibilityIdentifier("song-ink-shared-badge")
            }
            ForEach(theirs, id: \.noteID) { layer in
                PLBadge(text: String(localized: "\(layer.authorFirstName)'s drawing"), tone: .accent, icon: "pen-tool").accessibilityIdentifier(
                    "song-ink-teammate-badge")
            }
            if prefs.capo > 0 { PLBadge(text: capoDescription(key: key, capo: prefs.capo), tone: .accent) }
            if lyricsOnly { PLBadge(text: "Lyrics only") }
        }
        return VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 14) {
                    // ViewThatFits picks this row only when the title and byline fit on one line, so they need no line limit; with one, the
                    // audit's text-clipped check read them as cut beside This Sunday and the Schedule on the iPad, though the stack below takes over.
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(song.title).plText(.displayS).accessibilityAddTraits(.isHeader)
                        Text(song.subtitle).plText(.subhead, color: PLColor.textSecondary)
                    }
                    Spacer(minLength: 8)
                    if hasBadges { HStack(spacing: 6) { badges() } }
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(song.title).plText(.displayM).accessibilityAddTraits(.isHeader)
                    Text(song.subtitle).plText(.subhead, color: PLColor.textSecondary).padding(.top, 2).padding(.bottom, 6)
                    if hasBadges { PLFlowLayout(alignment: .center, spacing: 6) { badges() }.padding(.bottom, 6) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // A Songbook song the person can put in their lists or take out again (PLS-923), while the Songbook switch leaves Songbook songs out.
            if edit == nil, song.starter, !store.showStarterSongs {
                let picked = store.isPicked(song.id)
                let icon = picked ? "check" : "plus"
                PLButton(title: picked ? "In my songs" : "Add to my songs", variant: picked ? .secondary : .tinted, size: .sm, icon: icon) {
                    store.togglePick(song.id)
                }
                .accessibilityIdentifier("song-my-songs")
                // Without this the label cross-fades as the button narrows, and the wider "Add to my songs" shows outside the button for a moment.
                // The title changes as the press ends, so PLPressStyle's animation of the press would animate it too; only disablesAnimations
                // keeps that inner .animation from adding it back.
                .transaction(value: picked) {
                    $0.animation = nil
                    $0.disablesAnimations = true
                }
                .padding(.bottom, 6)
            }
            // The order the song is played in (PLS-750), above the chord diagrams: it is read before the song starts, the diagrams while it plays.
            // It reads the timed chart, whose order the recording sets when the team set none, so the line names what the click plays.
            if settings.showSongOrder, edit == nil {
                let order = SongOrder.shown(timedChart(song))
                if order.count >= 2 { SongOrderStrip(order: order) { sheet = .order }.padding(.bottom, 6) }
            }
            if prefs.showDiagrams, edit == nil, !lyricsOnly {
                let shown = sections(song)
                let names = ChordDiagramStrip.names(in: shown, display: display(song, prefs))
                if !names.isEmpty { ChordDiagramStrip(names: names, sound: CapoSound(song, prefs, shown)) { sheet = .chord($0) }.padding(.bottom, 6) }
            }
            if let edit {
                VStack(alignment: .leading, spacing: 8) {
                    if canEditTeam(edit.song) {
                        PLSegmentedControl(
                            ChartEditSession.Scope.allCases.map(\.rawValue),
                            selection: Binding(
                                get: { edit.scope.rawValue },
                                set: { v in
                                    let scope = ChartEditSession.Scope(rawValue: v) ?? .me
                                    withEdit { $0.setSide(scope) }
                                    if let side = self.edit?.scope { settings.lastEditScope = side }
                                })
                        )
                        .accessibilityIdentifier("edit-scope")
                    }
                    Text(editHint(edit)).plText(.footnote, color: PLColor.textSecondary).accessibilityIdentifier("edit-hint")
                        .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .named(Self.chartContent)).maxY }) {
                            helpBottom = $0
                            keepHelpInView()
                        }
                    if edit.scope == .all, typeSize.isAccessibilitySize { teamTools(song, edit) }
                    ChartBehindBanner(edit: edit, store: store)
                }
                .padding(.top, 6).padding(.bottom, 4)
            } else if let notice = prefs.markNotice {
                // The team changed a chord this person had marked: said once, here, until dismissed or the page is left.
                PLBanner(tone: .info, icon: "info", message: notice, onClose: { store.clearMarkNotice(song.id) })
                    .padding(.vertical, 6).accessibilityIdentifier("mark-notice")
            }
            if settings.myPart == .drums, let note = song.stageNote {
                Text(note).font(PLFont.sans(500, 14, relativeTo: .subheadline)).foregroundStyle(PLColor.note)
                    .padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PLColor.noteBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).padding(.vertical, 8)
            }
            Color.clear.frame(height: 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { headerHeight = $0 })
    }

    /// The Show notes switch hides drawings with the typed notes; Draw brings them up to draw on.
    func inkShown(_ prefs: SongPrefs) -> Bool { prefs.showNotes || drawing }

    /// The chart as this person sees it: the song with their marks on it (PLS-112), and a later section that repeats an earlier one in full
    /// drawn once and then reading "Chorus again", as in stage mode. Editing, the draft of the team's song with the draft marks, a hidden
    /// chord standing as a ghost, and every repeat written out so each chord is in reach.
    func sections(_ song: Song) -> [ChartSectionModel] {
        if let edit {
            return AddedChords.apply(edit.added, to: ChordMarks.apply(edit.marks, to: edit.sections, editing: true)).anchoredToChart(collapsing: false)
        }
        // The typed notes go on after repeats are folded, so a note on one verse does not unfold the repeats of it.
        return store.withLineNotes(
            AddedChords.apply(store.shownAddedChords(for: song), to: ChordMarks.apply(store.shownMarks(for: song), to: song.chart.sections, editing: false))
                .anchoredToChart, for: song)
    }

    func chart(_ song: Song, _ prefs: SongPrefs, columns: [[ChartSectionModel]], credits: Bool) -> some View {
        let editing = edit.map { e in
            ChartEditing(selected: e.selected, moving: e.moving?.anchor, onChord: { chordTapped($0) }, onWord: { wordTapped($0) })
        }
        return PLChordChart(
            sections: sections(song), display: display(song, prefs, nashville: numbers(prefs)), lyricsOnly: lyricsOnly(prefs), showNotes: prefs.showNotes,
            size: layout.size, columns: columns.count, columnsContent: columns, lineRows: layout.lineRows, credits: credits ? song.credits : [],
            footer: credits && (showsReady(song) || showsProgress) ? AnyView(footerRows(song, prefs)) : nil,
            onChordTap: edit == nil ? { sheet = .chord($0) } : nil,
            onNoteTap: edit == nil && prefs.showNotes && !drawing ? { sheet = .note(section: $0, line: $1) } : nil, beatsPerBar: song.beatsPerBar,
            reportsInkFrames: true, editing: editing,
            // The chord sounding lights only while the light is on: by default for a song whose chords all have timing, never for one the app only guesses.
            lit: edit == nil && lightOn(prefs) ? lit : nil,
            onSectionTap: sectionTap(song, prefs), sectionTapLabel: sectionTapLabeler(prefs),
            partSections: Set(parts.map(\.section)), onPartTap: edit == nil ? { _ = jumpToPart(of: $0) } : nil
        )
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    /// Whether a tap on a section's name catches the light up to it: the click plays and its light is on.
    func lightFollowsClick(_ prefs: SongPrefs) -> Bool { lightOn(prefs) && clicking && timeline != nil }

    /// Under the chart's last page: the person's progress mark (PLS-975), then Mark ready for a date's song.
    func footerRows(_ song: Song, _ prefs: SongPrefs) -> some View {
        VStack(spacing: 0) {
            if showsProgress {
                SongProgressRow(
                    progress: prefs.progress,
                    practiceBpm: prefs.practiceBpm,
                    songBpm: song.bpm,
                    offer: prefs.shownOffer,
                    onMark: { store.setProgress($0, for: song.id) },
                    onDismissOffer: { store.dismissCanPlayOffer(for: song.id) }
                )
            }
            if showsReady(song) {
                readyRow(song)
            }
        }
    }

    func readyRow(_ song: Song) -> some View {
        HStack {
            Spacer()
            // The chart's narrow last column proposed less than the words' width and broke "Mark ready" onto two lines. From the
            // accessibility sizes the words may still wrap, between words, so the button never goes wider than the column.
            PLReadyCheck(ready: Binding(get: { store.isReady(song.id) }, set: { store.setReady($0, for: song.id) }), large: true)
                .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: false)
            Spacer()
        }
        .padding(.top, 20)
    }

    /// The scrolling chart's content, where a place stays the same however far the chart is scrolled.
    static let chartContent = "song-chart-content"

    func scrollingChart(_ song: Song, _ prefs: SongPrefs) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(song, prefs)
                chart(song, prefs, columns: layout.pages.first ?? [[]], credits: true)
            }
            .padding(.horizontal, margin).padding(.top, 4).padding(.bottom, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .coordinateSpace(.named(Self.chartContent))
            .inkLayer(
                songID: song.id, key: song.chartKey(prefs), capo: prefs.capo, lyricsOnly: lyricsOnly(prefs), unit: layout.size, draws: drawing,
                editable: edit == nil,
                shown: inkShown(prefs), fingerPassesAbove: 4 + headerHeight, paletteFloats: { paletteFloats = $0 }
            )
            .overlayPreferenceValue(InkFramesKey.self) { frames in
                ChordFollower(frames: frames, target: lit) { followChord(at: $0) }
            }
        }
        .scrollPosition($scroll)
        .onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y + $0.contentInsets.top }) { _, y in scrollY = y }
        .onChange(of: chartArea.height) { keepHelpInView() }
        .onScrollPhaseChange { _, new in
            let touching = new == .interacting || new == .decelerating || new == .tracking
            follow.send(.touching(touching))
            if touching { helpKeptFrom = nil }
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    func pagedChart(_ song: Song, _ prefs: SongPrefs) -> some View {
        VStack(spacing: 0) {
            // The header takes the height it needs, so a tall one at the largest text sizes does not cut its title to one line (PREB-49). When too little is left to page the chart, refit scrolls it.
            header(song, prefs).fixedSize(horizontal: false, vertical: true).padding(.horizontal, margin).padding(.top, 4)
            TabView(
                selection: Binding(
                    get: { page },
                    set: { new in
                        if new != page { follow.send(.swiped) }
                        page = new
                    })
            ) {
                ForEach(Array(layout.pages.enumerated()), id: \.offset) { i, columns in
                    VStack(alignment: .leading, spacing: 0) {
                        chart(song, prefs, columns: columns, credits: i == layout.pages.count - 1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, margin)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .inkLayer(
                        songID: song.id, key: song.chartKey(prefs), capo: prefs.capo, lyricsOnly: lyricsOnly(prefs), unit: layout.size,
                        draws: drawing && i == page, shown: inkShown(prefs),
                        paletteFloats: { paletteFloats = $0 }
                    )
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
            .accessibilityLabel("Chart page \(page + 1) of \(layout.pages.count)")
        }
    }
}
