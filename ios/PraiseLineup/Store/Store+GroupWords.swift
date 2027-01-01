import Domain
import Foundation

extension Store {
    var kind: GroupKind { groupStore.kind }
    var words: GroupWords { GroupWords(kind: kind) }

    /// The words of the group that holds a song, which need not be the open one: Library lists every group's songs.
    func words(ofSong id: String) -> GroupWords {
        parkedGroup(holdingSong: id).flatMap(parkedGroup).map { GroupWords(kind: $0.church.kind) } ?? words
    }
}

extension Store {
    /// Each group's name for chips and tags: "New Life" for "New Life Church". VoiceOver and every other place keep the full name.
    func tagName(of id: UUID) -> String {
        guard let group = groups.first(where: { $0.id == id }) else { return "" }
        return ShortName.tag(of: group.church, among: groups.map(\.church))
    }
}

extension ShortName {
    /// The name for chips and tags: the short form, unless another of this person's groups would show the same words.
    static func tag(of church: GroupDTO, among all: [GroupDTO]) -> String {
        let short = of(church.name, kind: church.kind)
        let clash = all.contains { $0.id != church.id && ($0.name == short || of($0.name, kind: $0.kind) == short) }
        return clash ? church.name : short
    }
}
