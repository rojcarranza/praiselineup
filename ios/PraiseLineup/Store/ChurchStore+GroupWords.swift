import Foundation

extension ChurchStore {
    var kind: GroupKind { state.account?.church?.kind ?? .church }
    var words: GroupWords { GroupWords(kind: kind) }
}

extension ChurchStore {
    /// Each group's name for chips and tags: "New Life" for "New Life Church". VoiceOver and every other place keep the full name.
    func tagName(of id: UUID) -> String {
        guard let group = groups.first(where: { $0.id == id }) else { return "" }
        return ShortName.tag(of: group.church, among: groups.map(\.church))
    }
}

extension ShortName {
    /// The name for chips and tags: the short form, unless another of this person's groups would show the same words.
    static func tag(of church: ChurchDTO, among all: [ChurchDTO]) -> String {
        let short = of(church.name, kind: church.kind)
        let clash = all.contains { $0.id != church.id && ($0.name == short || of($0.name, kind: $0.kind) == short) }
        return clash ? church.name : short
    }
}
