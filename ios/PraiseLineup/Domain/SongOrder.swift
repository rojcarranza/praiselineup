import Foundation

/// The order a song is played in, shown as a guide above its chart (PLS-750): the order the chart writes its sections in, or the play order
/// the team agreed on (`{x_order}`, `ChordProSong.order`), which the click, the band backing and the chord lights already follow. It sits
/// behind a feature switch (TECH-SPEC section 13) that stays off until the owner turns it on.
enum SongOrder {
    /// The feature switch, read through `AppStatusModel.isEnabled` with the default `fallback: false`.
    static let switchKey = "song-order"

    /// Release builds: set to true in the release that shows signed-out people the order. They have no server switch to read, so they
    /// follow this one (TECH-SPEC section 13). Debug builds turn it on for one run with `-plSongOrder`.
    static let releaseEnabled = false

    #if DEBUG
        nonisolated(unsafe) static var forced = CommandLine.arguments.contains("-plSongOrder")
    #else
        static let forced = false
    #endif

    /// Whether the feature is on: a signed-in person follows the server's switch, their open group's own setting first; a signed-out person
    /// follows the build-time switch, since no server answers them.
    static func isOn(signedIn: Bool, serverSwitch: () -> Bool) -> Bool {
        if forced { return true }
        return signedIn ? serverSwitch() : releaseEnabled
    }

    /// The sections in the order the chart writes them, named as `ChordTiming` names them when it writes a play order: a section with lines by
    /// its label, a repeat by the section it repeats, as many times as its count says. A section with neither is not played. A section with
    /// lines and no label is "Part N", N its place in the chart, as Listen's part buttons call it.
    static func written(_ sections: [ChartSectionModel]) -> [String] {
        sections.enumerated().flatMap { index, section -> [String] in
            if let target = section.repeatTarget { return Array(repeating: target, count: max(section.repeatCount ?? 1, 1)) }
            guard !section.lines.isEmpty else { return [] }
            return [section.label ?? String(localized: "Part \(index + 1)")]
        }
    }

    /// The order the chart is played in: its play order while that still fits it, as the click plays it, else as written.
    static func shown(_ chart: ChordProSong) -> [String] {
        chart.sections.fitting(chart.order) ?? written(chart.sections)
    }

    /// Whether the team set an order of its own: a play order that fits the chart and is not the written order.
    static func isTeamOrder(_ chart: ChordProSong) -> Bool {
        guard let order = chart.sections.fitting(chart.order) else { return false }
        return order != written(chart.sections)
    }

    /// One tag of the strip: a section and how many times in a row it is played.
    struct Run: Hashable {
        var name: String
        var times: Int
    }

    /// The order as the strip draws it: a section played more than once in a row is one tag with its count.
    static func runs(_ order: [String]) -> [Run] {
        order.reduce(into: []) { runs, name in
            if runs.last?.name == name { runs[runs.count - 1].times += 1 } else { runs.append(Run(name: name, times: 1)) }
        }
    }

    /// What VoiceOver reads for the strip: "Song order: Verse 1, Chorus 2 times, Bridge".
    static func spoken(_ order: [String]) -> String {
        let parts = runs(order).map { $0.times > 1 ? String(localized: "\($0.name) \($0.times) times") : $0.name }
        return String(localized: "Song order: \(parts.joined(separator: ", "))")
    }

    /// The chart's text with `order` as its play order. The written order takes the line out, so the chart reads as one that never had one.
    static func setting(_ order: [String], in chordPro: String) -> String {
        ChordPro.settingOrder(in: chordPro, to: order == written(ChordPro.parse(chordPro).sections) ? nil : order)
    }
}

/// The order being changed in the Song order sheet (PLS-750). Every section of the chart stays in it at least once: an order that leaves one
/// out no longer fits the chart, and nothing would play it (`ChartSectionModel.playing(in:)`).
struct SongOrderDraft: Equatable {
    /// One place in the order. The id follows it through moves, so a drag of the second Chorus moves that one and not the first.
    struct Item: Hashable, Identifiable {
        let id: Int
        let name: String
    }

    /// The order as the chart writes it, which Back to written order goes back to.
    let written: [String]
    /// The order the sheet opened on, which Save is measured against.
    let saved: [String]
    private(set) var items: [Item]
    private var made: Int

    init(saved: [String], written: [String]) {
        self.written = written
        self.saved = saved
        items = saved.enumerated().map { Item(id: $0.offset, name: $0.element) }
        made = saved.count
    }

    var order: [String] { items.map(\.name) }
    var changed: Bool { order != saved }
    var isWritten: Bool { order == written }

    /// What Add a section offers: each section once, in the order the chart writes them.
    var sections: [String] { written.reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }

    /// Only a section played more than once can lose a place.
    func canRemove(_ id: Item.ID) -> Bool {
        guard let item = items.first(where: { $0.id == id }) else { return false }
        return items.count { $0.name == item.name } > 1
    }

    /// Puts the item before the one with id `target`, or last when `target` is nil.
    mutating func move(_ id: Item.ID, before target: Item.ID?) {
        guard id != target, let from = items.firstIndex(where: { $0.id == id }) else { return }
        let item = items.remove(at: from)
        let to = target.flatMap { t in items.firstIndex { $0.id == t } } ?? items.endIndex
        items.insert(item, at: to)
    }

    /// One place up (-1) or down (+1), for VoiceOver's Move up and Move down. Says the new place, or nil when it stayed.
    @discardableResult mutating func step(_ id: Item.ID, by offset: Int) -> Int? {
        guard let from = items.firstIndex(where: { $0.id == id }), items.indices.contains(from + offset), offset != 0 else { return nil }
        items.swapAt(from, from + offset)
        return from + offset
    }

    mutating func add(_ name: String) {
        guard sections.contains(name) else { return }
        items.append(Item(id: made, name: name))
        made += 1
    }

    mutating func remove(_ id: Item.ID) {
        guard canRemove(id) else { return }
        items.removeAll { $0.id == id }
    }

    mutating func backToWritten() {
        items = written.enumerated().map { Item(id: made + $0.offset, name: $0.element) }
        made += written.count
    }
}

extension ChurchStore {
    /// Whether the song order guide is on for this person (`SongOrder.isOn`); the app sets `songOrderSwitch` at launch.
    var songOrderOn: Bool { songOrderSwitch() }

    /// Saves the team's order of a song as its chart's play order, kept as a version of the song as any chart edit is (`saveEdited`). The
    /// order is checked against the song as it is now, which a sync may have changed since the sheet opened: false when it no longer fits.
    @discardableResult func saveSongOrder(_ order: [String], for id: String) -> Bool {
        guard var song = song(id) else { return false }
        let sections = song.chart.sections
        guard ChordTiming.isOrderable(sections), sections.fitting(order) != nil else { return false }
        let text = SongOrder.setting(order, in: song.chordPro)
        guard text != song.chordPro else { return true }
        song.chordPro = text
        saveEdited(song)
        return true
    }
}
