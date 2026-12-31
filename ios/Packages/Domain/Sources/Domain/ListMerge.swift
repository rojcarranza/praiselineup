extension Array where Element: Hashable {
    /// A list that is saved whole, joined with what others saved to it meanwhile: `theirs`, the list the server holds now, with what this phone
    /// changed in `base`, the list its changes are counted from. An entry goes only when it was taken off here or there, never because one side
    /// had not heard of it. The order is theirs with the new entries last, unless the entries were put in another order here.
    public func joined(with theirs: [Element], from base: [Element]) -> [Element] {
        guard theirs != base else { return self }
        let (mine, before, there) = (Set(self), Set(base), Set(theirs))
        if filter(there.contains) == theirs.filter(mine.contains) {
            return theirs.filter { mine.contains($0) || !before.contains($0) } + filter { !before.contains($0) && !there.contains($0) }
        }
        let added = filter { !before.contains($0) }
        guard filter(before.contains) == base.filter(mine.contains) else {
            return filter { there.contains($0) || !before.contains($0) } + theirs.filter { !mine.contains($0) && !before.contains($0) }
        }
        return theirs.filter { mine.contains($0) == before.contains($0) } + added
    }

    /// The list that changes here are counted from, after one more that made `old` into `new`: an entry taken off counts as there before and one
    /// put in as not, also where the server's list said otherwise. So what a person did last with an entry holds in `joined`: a day marked and
    /// taken off again on one phone goes, though another phone of theirs marked it meanwhile.
    public func counting(from old: [Element], to new: [Element]) -> [Element] {
        let (was, now, base) = (Set(old), Set(new), Set(self))
        return filter { was.contains($0) || !now.contains($0) } + old.filter { !now.contains($0) && !base.contains($0) }
    }
}
