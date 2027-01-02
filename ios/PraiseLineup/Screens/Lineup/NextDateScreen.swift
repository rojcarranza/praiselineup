import Domain
import SwiftUI
import UIKit

/// Where the first tab goes: a song's chart, the schedule, the leader's lineup editor or a date's page.
enum DateRoute: Hashable {
    /// A song's chart as a setlist plays it, This Sunday's or another date's; nil for a song on no setlist, such as one of Practice.
    case song(String, from: SongScreen.Setlist? = .nextDate)
    case schedule
    /// The setlist editor of a group's next date. The place names the group, since an iPad makes the page again each time its section is
    /// chosen: a page made again after another group opened would take that group's date.
    case lineupEditor(FormGroup)
    /// A date's own page, which a tapped "Schedule changed" push opens.
    case date(String)
    /// A church event's page, which a tapped "New event" push opens.
    case event(String)
    /// All earlier dates.
    case earlier

    var isSong: Bool { if case .song = self { true } else { false } }
}

/// This Sunday (PRD 7.1 screen 6, design NextDateScreen): the service, a banner, ready progress, Start stage mode, the lineup
/// and the leader's script note, on one screen (design decision: This Sunday and the lineup merged).
struct NextDateScreen: View {
    /// The song open beside the list on iPad.
    var selection: String?
    var onOpen: (DateRoute) -> Void
    var onStage: () -> Void

    @Environment(Store.self) private var store
    @Environment(DisplaySettings.self) private var settings
    @Environment(SyncEngine.self) private var sync
    @Environment(\.dynamicTypeSize) private var typeSize
    private let connectivity = Connectivity.shared

    var body: some View {
        let service = store.nextDate
        let songs = store.lineup
        let roles = store.myRoles(in: service)
        ScrollView {
            VStack(alignment: .leading, spacing: PLSpace.s6) {
                PLGroupTitleLine()
                AppStatusBanners()
                if store.words.isBand && !store.hasPlannedDate {
                    nothingPlanned
                    if store.showsGroupGuide { GroupGettingStartedCard(onRoute: onOpen, onStage: onStage) }
                } else {
                    Text(service.whenLine).plText(.overline, color: PLColor.accent)
                    NotSentDate(dateID: service.id)
                    if store.showsGroupGuide { GroupGettingStartedCard(onRoute: onOpen, onStage: onStage) }
                    if service.kind != .service { DateFacts(service: service) }
                    if case .updateRequired = sync.status.outcome {
                        PLBanner(
                            tone: .danger, title: "Update the app",
                            message: String(
                                localized:
                                    "This version is too old to sync. Your songs and setlist stay on this \(plDeviceName); update PraiseLineup to share changes again."
                            )
                        )
                        .accessibilityIdentifier("update-required-banner")
                    } else if connectivity.isOffline {
                        PLBanner(tone: .offline, title: "Offline", message: String(localized: "Showing the setlist saved on this \(plDeviceName)."))
                    }
                    banner(roles: roles)
                    readyCard(songs: songs, roles: roles)
                    TodaysPracticeCard { song, target in onOpen(.song(song.id, from: target.dateID == nil ? nil : .nextDate)) }
                    lineup(songs)
                    SetlistPlaylistButton(serviceID: service.id)
                    NewReleasesButton()
                    scriptNote
                }
            }
            .padding(.horizontal, PLLayout.screenMargin).padding(.bottom, PLSpace.s9)
        }
        .plScreenBackground()
        .plRefreshable { await sync.syncNow() }
        .navigationTitle(store.words.homeTitle)
        .onAppear { connectivity.start() }
    }

    /// A band with nothing on the schedule: the leader plans a gig, a member waits for one (PRD 7.3 screen 26).
    private var nothingPlanned: some View {
        PLCard {
            VStack(alignment: .leading, spacing: PLSpace.s4) {
                Text("Nothing planned").plText(.headline)
                Text(
                    store.isLeader
                        ? "Plan a gig or a rehearsal with a place and its sets, then build the setlist and tell the band."
                        : "Your leader hasn't planned a gig or a rehearsal yet."
                ).plText(.subhead, color: PLColor.textSecondary)
                if store.isLeader { PLButton(title: "Plan a gig", variant: .tinted, icon: "plus") { onOpen(.schedule) }.accessibilityIdentifier("plan-a-gig") }
            }
        }
    }

    // MARK: Banner

    /// The leader's announcement until it is dismissed, then whether this person is scheduled (design NextDateScreen).
    @ViewBuilder private func banner(roles: [String]) -> some View {
        if store.showsAnnouncement, let announcement = store.announcement {
            let leaderFirst = announcement.from.split(separator: " ").first.map(String.init) ?? String(localized: "the leader")
            PLBanner(tone: .announcement, title: String(localized: "From \(leaderFirst)"), message: announcement.text, onClose: { store.dismissAnnouncement() })
        } else if !roles.isEmpty {
            let roleList = ListFormatter.localizedString(byJoining: roles.map(plLocalizedString))
            let message =
                store.isSynced
                ? store.words.parts(roleList, on: store.nextDate.kind, at: store.nextDate.time)
                : String(localized: "\(roleList) · run-through \(SampleGroup.runThrough), service \(store.nextDate.time).")
            PLBanner(
                tone: .scheduled,
                title: store.words.isBand ? String(localized: "You're scheduled this gig") : String(localized: "You're scheduled this Sunday"),
                message: message
            ) {
                seeSchedule
            }
        } else {
            let next = store.nextServiceOfMine.map { Self.nextLine($0.shortDate, roles: store.myRoles(in: $0)) } ?? ""
            let message = [next, String(localized: "You can still practise the setlist.")].filter { !$0.isEmpty }.joined(separator: " ")
            PLBanner(
                tone: .unscheduled,
                title: store.words.isBand ? String(localized: "You're not scheduled this gig") : String(localized: "You're not scheduled this Sunday"),
                message: message
            ) {
                seeSchedule
            }
        }
    }

    private var seeSchedule: some View {
        Button {
            onOpen(.schedule)
        } label: {
            Text("See schedule").font(PLFont.sans(600, 14, relativeTo: .subheadline)).foregroundStyle(PLColor.accent)
                .padding(.top, 4).frame(minHeight: PLLayout.hitMin, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(PLPressStyle())
    }

    /// "Next: Sun 15 Nov on keys.", "Next: Sun 15 Nov on acoustic guitar and bass." or "Next: Sun 15 Nov as leader." when that is the only role.
    static func nextLine(_ date: String, roles: [String]) -> String {
        let leader = DateRole.leader.rawValue
        let playing = roles.filter { $0 != leader }.map { plLocalizedString($0).lowercased() }
        if playing.isEmpty { return roles.contains(leader) ? String(localized: "Next: \(date) as leader.") : "" }
        return String(localized: "Next: \(date) on \(ListFormatter.localizedString(byJoining: playing)).")
    }

    // MARK: Ready card

    private func readyCard(songs: [Song], roles: [String]) -> some View {
        let mine = songs.filter { store.isReady($0.id) }.count
        let left = songs.count - mine
        let team = store.people
        let teamReady = team.filter { store.isTeammateReady($0) }.count
        let playing = ListFormatter.localizedString(byJoining: roles.filter { $0 != DateRole.leader.rawValue }.map { plLocalizedString($0).lowercased() })
        // At the largest text size the ring goes above its words, which beside it would break a word to share the width (PREB-44).
        let ringAndWords = typeSize >= .accessibility5 ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14)) : AnyLayout(HStackLayout(spacing: 14))
        return PLCard(padding: 18) {
            VStack(alignment: .leading, spacing: PLSpace.s6) {
                ringAndWords {
                    if !songs.isEmpty { PLProgressRing(value: mine, total: songs.count, size: 56, label: songsReadyText(mine, of: songs.count)) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(
                            songs.isEmpty
                                ? String(localized: "No songs to practise")
                                : left == 0
                                    ? (store.words.isBand ? String(localized: "You're ready for the gig") : String(localized: "You're ready for Sunday"))
                                    : String(localized: "\(left) songs left to practise")
                        ).plText(.headline)
                        Text(
                            roles.isEmpty
                                ? (store.words.isBand
                                    ? String(localized: "\(store.teamName) · not playing this gig")
                                    : String(localized: "\(store.teamName) · not playing this week"))
                                : playing.isEmpty
                                    ? String(localized: "\(store.teamName) · you're leading") : String(localized: "\(store.teamName) · you're on \(playing)")
                        )
                        .plText(.subhead, color: PLColor.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                // At accessibility text sizes the avatars grow and the row cannot hold them, the count and Edit team (the iPad's
                // column squeezed the button, then the count, to a sliver), so each goes on its own line there.
                if typeSize.isAccessibilitySize {
                    avatars(team)
                    teamCount(teamReady, of: team.count)
                    if store.isLeader { editTeam }
                } else {
                    TeamLine {
                        avatars(team)
                        // The hidden word holds the count's narrowest width: its longest word, which the line never breaks.
                        ZStack(alignment: .topLeading) {
                            Text(store.words.isBand ? "bandmates" : "teammates").plText(.footnote).fixedSize().hidden()
                            teamCount(teamReady, of: team.count)
                        }
                        if store.isLeader { editTeam }
                    }
                }
                PLButton(title: "Start stage mode", size: .lg, icon: "play", full: true, action: onStage).disabled(songs.isEmpty)
            }
        }
    }

    // MARK: Lineup

    /// Drummers see the tempo in the chip and the feel under the title (design NextDateScreen). The leader edits the lineup here
    /// (piece 6, wireframe screen 8), or builds one when this Sunday has none yet.
    private func lineup(_ songs: [Song]) -> some View {
        let drums = settings.myPart == .drums
        // At the largest text size Edit lineup goes under the heading, which beside it would break a word to share the width (PREB-44).
        let heading = typeSize >= .accessibility5 ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: PLSpace.s4))
        return VStack(alignment: .leading, spacing: 6) {
            heading {
                Text("Setlist · \(songs.count) songs").font(PLFont.sans(600, 13, relativeTo: .footnote))
                    .foregroundStyle(PLColor.textSecondary).accessibilityAddTraits(.isHeader).frame(maxWidth: .infinity, alignment: .leading)
                if store.isLeader && !songs.isEmpty {
                    Button {
                        onOpen(.lineupEditor(FormGroup(store)))
                    } label: {
                        HStack(spacing: 4) {
                            PLIcon(name: "pencil", size: 14, color: PLColor.accent)
                            Text("Edit setlist").font(PLFont.sans(600, 14, relativeTo: .subheadline)).foregroundStyle(PLColor.accent)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .frame(minHeight: PLLayout.hitMin).contentShape(Rectangle())
                    }
                    .buttonStyle(PLPressStyle()).accessibilityLabel("Edit setlist")
                }
            }
            .padding(.horizontal, PLSpace.s6)
            if let emptied = store.emptiedSetlistText(on: service) {
                PLCard {
                    VStack(alignment: .leading, spacing: PLSpace.s4) {
                        Text("No songs in this setlist").plText(.headline)
                        Text(emptied).plText(.subhead, color: PLColor.textSecondary)
                        PLButton(title: "Edit setlist", variant: .tinted, icon: "pencil") { onOpen(.lineupEditor(FormGroup(store))) }
                    }
                }
            } else if songs.isEmpty {
                PLCard {
                    VStack(alignment: .leading, spacing: PLSpace.s4) {
                        Text("No setlist yet").plText(.headline)
                        Text(emptyLineupText).plText(.subhead, color: PLColor.textSecondary)
                        if store.isLeader { PLButton(title: "Build setlist", variant: .tinted, icon: "plus") { onOpen(.lineupEditor(FormGroup(store))) } }
                    }
                }
            } else if service.sets.isEmpty {
                PLListGroup(inset: false) {
                    ForEach(Array(songs.enumerated()), id: \.element.id) { i, song in songRow(i, song, drums: drums) }
                }
            } else {
                setGroups(drums: drums)
            }
        }
    }

    private var service: GroupDate { store.nextDate }

    /// A gig's songs set by set, each under its own header with its length (design NextGigScreen).
    private func setGroups(drums: Bool) -> some View {
        let lineup = store.lineup(for: service.id)
        return VStack(alignment: .leading, spacing: PLSpace.s6) {
            ForEach(0..<service.setCount, id: \.self) { set in
                let entries = lineup.entries(inSet: set, of: service.setCount)
                let songs = entries.compactMap { store.lineupSong($0) }
                VStack(alignment: .leading, spacing: 6) {
                    PLSetHeader(
                        set: set + 1, name: service.setName(set), count: songs.count,
                        planned: service.setMinutes(set), estimate: Self.minutes(of: songs))
                    PLListGroup(inset: false) {
                        ForEach(Array(songs.enumerated()), id: \.element.id) { i, song in songRow(i, song, drums: drums) }
                        if songs.isEmpty {
                            Text("No songs in this set yet.").plText(.subhead, color: PLColor.textSecondary).padding(PLSpace.s6).frame(
                                maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
    }

    /// About how long songs run: a song takes about four minutes whatever its tempo (the app does not know its length).
    static func minutes(of songs: [Song]) -> Int { songs.count * 4 }

    private func songRow(_ i: Int, _ song: Song, drums: Bool) -> some View {
        let linked = ReferenceLink.links(store.lineup(for: service.id).entries.first { $0.songID == song.id }?.links)
        return VStack(alignment: .leading, spacing: 0) {
            plainSongRow(i, song, drums: drums)
            ReferenceLinkRow(links: linked).padding(.horizontal, PLSpace.s5).padding(.bottom, PLSpace.s3)
        }
        // The open song's tint fills its whole row, its links included, and the setlist's card clips it. Its shape is named: a plain
        // `background(_:)` here drew in the card's rounded shape, leaving the card's white in each corner of the row (iOS 27).
        // The tint keeps the grey artist line at AA; on the sunken grey it fell to 4.2:1.
        .background(selection == song.id ? PLColor.surfaceTint : .clear, in: Rectangle())
    }

    private func plainSongRow(_ i: Int, _ song: Song, drums: Bool) -> some View {
        PLSongRow(
            index: i + 1, title: song.title, artist: drums ? song.feel ?? song.artist : song.artist,
            keyName: drums ? "\(song.bpm)" : song.key, tempo: drums ? nil : song.bpm, time: song.time,
            ready: store.isReady(song.id), keyLabel: drums ? String(localized: "\(song.bpm) beats per minute") : nil
        ) { onOpen(.song(song.id)) }.progress(store.shownProgress(song.id))
            .accessibilityIdentifier("song-\(song.id)")
    }

    /// This Sunday's leader by first name, for the script note and the empty lineup; "The leader" when a church on the server has none set.
    private var leaderFirst: String { store.leaderFirstName(of: store.nextDate) ?? String(localized: "The leader") }

    /// The empty setlist's line, a whole sentence for each kind of group and each reader.
    private var emptyLineupText: String {
        if store.isLeader {
            return store.words.isBand
                ? String(localized: "Add this gig's songs from the library and publish them to the band.")
                : String(localized: "Add this Sunday's songs from the library and publish them to the team.")
        }
        return store.words.isBand
            ? String(localized: "\(leaderFirst) hasn't published this gig's songs yet.")
            : String(localized: "\(leaderFirst) hasn't published this Sunday's songs yet.")
    }

    private func avatars(_ team: [Member]) -> some View {
        // They wrap: on one line five of them at the accessibility text sizes, or a big team at any size, stood wider than the column,
        // which set the whole page's width and centred it past both edges (PREB-44, PREB-51).
        PLFlowLayout(spacing: -6) {
            ForEach(team) { PLAvatar(name: $0.name, userID: $0.key.account, size: 30, ready: store.isTeammateReady($0)) }
        }
        .accessibilityElement(children: .combine)
    }

    private func teamCount(_ ready: Int, of total: Int) -> some View {
        Text(store.words.isBand ? "\(ready) of \(total) bandmates ready" : "\(ready) of \(total) teammates ready")
            .plText(.footnote, color: PLColor.textSecondary)
    }

    private var editTeam: some View {
        Button {
            onOpen(.schedule)
        } label: {
            HStack(spacing: 4) {
                PLIcon(name: "pencil", size: 14, color: PLColor.accent)
                Text(editTeamTitle).font(PLFont.sans(600, 14, relativeTo: .subheadline)).foregroundStyle(PLColor.accent)
            }
            .fixedSize(horizontal: true, vertical: false)  // never squeezed to a sliver; the count beside it wraps instead
            .frame(minHeight: PLLayout.hitMin).contentShape(Rectangle())
        }
        .buttonStyle(PLPressStyle()).accessibilityLabel(editTeamTitle)
    }

    /// A band's people on a date are its parts, as the date's menu calls them.
    private var editTeamTitle: String { store.words.isBand ? store.words.editMenuItem : String(localized: "Edit team") }

    /// The leader's script note and reference link from the lineup (piece 6); nothing when the lineup has none.
    @ViewBuilder private var scriptNote: some View {
        let lineup = store.lineup(for: store.nextDate.id)
        let note = lineup.scriptNote?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let link = lineup.link.flatMap { URL(string: $0) }
        if !note.isEmpty || link != nil {
            PLCard(variant: .tint, padding: PLSpace.s6) {
                VStack(alignment: .leading, spacing: PLSpace.s4) {
                    if !note.isEmpty {
                        HStack(alignment: .top, spacing: 12) {
                            PLIcon(name: "scroll-text", size: 20, color: PLColor.accent)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(leaderFirst)'s script note").font(PLFont.sans(600, 15, relativeTo: .subheadline)).foregroundStyle(
                                    PLColor.accentSoftText)
                                Text(note).plText(.subhead)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                    if let link {
                        // At the accessibility text sizes the address goes under the words, as the note goes under its heading above:
                        // beside them "Reference" broke across lines and too little of the address showed to recognise it (PREB-52).
                        let large = typeSize.isAccessibilitySize
                        let words = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 12))
                        Link(destination: link) {
                            HStack(alignment: large ? .top : .center, spacing: 12) {
                                PLIcon(name: "presentation", size: 20, color: PLColor.accent)
                                words {
                                    Text("Reference link").font(PLFont.sans(600, 15, relativeTo: .subheadline)).foregroundStyle(PLColor.accent)
                                    Text(link.host() ?? link.absoluteString).plText(.footnote, color: PLColor.textSecondary).lineLimit(1)
                                }
                            }
                            .multilineTextAlignment(.leading)  // a Link centres its lines, and "Reference link" takes two in the iPad's column
                            .frame(minHeight: PLLayout.hitMin).contentShape(Rectangle())
                        }
                        .accessibilityLabel("Reference link, \(link.host() ?? link.absoluteString)")
                    }
                }
            }
        }
    }
}

/// The ready card's team below the accessibility text sizes (PREB-51): the avatars, the count and Edit team on one line, as the design
/// draws them, while the count keeps its longest word whole beside the avatars. Otherwise the avatars take lines of their own above the
/// other two, so no team sets the page's width. Its children are the avatars, the count and, for the leader, Edit team.
private struct TeamLine: Layout {
    var spacing: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = arrange(width: proposal.width, subviews: subviews)
        return CGSize(width: proposal.width ?? frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, arrange(width: bounds.width, subviews: subviews)) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(width: CGFloat?, subviews: Subviews) -> [CGRect] {
        let oneLine = subviews[0].sizeThatFits(.unspecified)
        let button = subviews.count > 2 ? subviews[2].sizeThatFits(.unspecified) : nil
        let buttonRoom = button.map { $0.width + spacing } ?? 0
        let width = width.flatMap { $0.isFinite ? $0 : nil } ?? oneLine.width + spacing + subviews[1].sizeThatFits(.unspecified).width + buttonRoom
        let beside = oneLine.width + spacing + subviews[1].sizeThatFits(ProposedViewSize(width: 0, height: nil)).width + buttonRoom <= width

        let avatars = beside ? oneLine : subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
        let countX = beside ? oneLine.width + spacing : 0
        let countWidth = width - countX - buttonRoom
        let countHeight = subviews[1].sizeThatFits(ProposedViewSize(width: countWidth, height: nil)).height
        let lineHeight = max(countHeight, button?.height ?? 0, beside ? avatars.height : 0)
        // The ready mark stands a little below an avatar, so a line under the avatars starts clear of it.
        let lineY = beside ? 0 : avatars.height + PLSpace.s2

        var frames = [
            CGRect(x: 0, y: beside ? (lineHeight - avatars.height) / 2 : 0, width: avatars.width, height: avatars.height),
            CGRect(x: countX, y: lineY + (lineHeight - countHeight) / 2, width: countWidth, height: countHeight),
        ]
        if let button {
            frames.append(CGRect(x: width - button.width, y: lineY + (lineHeight - button.height) / 2, width: button.width, height: button.height))
        }
        return frames
    }
}
