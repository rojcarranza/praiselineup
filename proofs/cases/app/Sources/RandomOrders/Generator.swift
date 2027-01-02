import Foundation

/// The same numbers for the same seed, on every computer.
struct Dice: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Makes up an order as it is played. It throws steps until a screen offers one, so an order holds only what a person could do.
@MainActor
struct Generator {
    private var dice: Dice
    private var left: Int
    /// Steps that go on from an earlier one; other steps may come between them.
    private var plan: [String] = []

    init(seed: UInt64) {
        dice = Dice(seed: seed)
        left = Int.random(in: 10...28, using: &dice)
    }

    mutating func next(_ order: Order) async -> String? {
        guard left > 0 else { return nil }
        left -= 1
        for _ in 0..<200 {
            if plan.isEmpty, chance(35) { plan = story() }
            let isPlanned = !plan.isEmpty && chance(75)
            let step = isPlanned ? plan.removeFirst() : any()
            if await order.make(step) { return step }
        }
        return nil
    }

    private mutating func chance(_ percent: Int) -> Bool { Int.random(in: 0..<100, using: &dice) < percent }
    private mutating func one(_ of: [String]) -> String { of.randomElement(using: &dice)! }
    private mutating func n() -> Int { Int.random(in: 1...3, using: &dice) }
    private mutating func phone() -> String { one(["A", "B"]) }
    private mutating func group() -> String { one(["grace", "grace", "hope"]) }

    /// A change on a screen, as each kind is about as likely.
    private mutating func change(of kind: String? = nil) -> String {
        switch kind ?? one(["song", "date", "setlist", "event", "post", "people", "shared"]) {
        case "song":
            return one([
                "adds song", "renames song \(n())", "renames song \(n())", "times song \(n())", "times song \(n())", "removes song \(n())",
                "removes song \(n())", "removes song \(n())", "opens song \(n())", "saves song", "sings song \(n())", "corrects song \(n())",
            ])
        case "date":
            return one([
                "adds date", "moves date \(n())", "places date \(n())", "places date \(n())", "removes date \(n())",
                "assigns date \(n()) \(one(["anna", "ben", "cas", "cas"]))",
                "assigns date \(n()) \(one(["anna", "ben", "cas"]))",
            ])
        case "setlist":
            let date = "date \(n())"
            let song = "song \(n())"
            return one([
                "plays \(date) \(song)", "plays \(date) \(song)", "drops \(date) \(song)", "turns \(date)", "notes \(date) \(song)", "scripts \(date)",
                "links \(date)",
                "beats \(date) \(song)", "keys \(date) \(song)", "publishes \(date)", "publishes \(date)", "readies date 1 \(song)",
            ])
        case "people":
            let person = "person \(n())"
            return one([
                "adds person", "adds person", "adds person again", "renames \(person)", "removes \(person)", "links \(person) \(one(["cas", "ben", "dana"]))",
                "assigns date \(n()) \(person)", "assigns date \(n()) \(person)", "adds part",
                "adds part \(one(["cello", "Cello"]))", "removes part \(n())",
            ])
        case "shared":
            let who = one(["anna", "ben", "dana"])
            return one([
                "marks away \(n())", "marks away \(n())", "unmarks away \(n())", "misses date \(n())", "misses date \(n())", "makes date \(n())",
                "reports post \(n())", "reports post \(n())", "keeps post \(n())", "rejects post \(n())", "blocks \(who)", "unblocks \(who)",
                "leads date \(n())", "leads date \(n())", "stops leading",
            ])
        case "event": return one(["adds event", "edits event \(n())", "edits event \(n())", "removes event \(n())"])
        default: return one(["writes post", "writes announcement", "removes post \(n())", "removes post \(n())"])
        }
    }

    /// A change of what a person keeps for themselves, most often of the first songs, so that two phones meet on one.
    private mutating func own(on place: String? = nil) -> String {
        let song = "\(place ?? one(["song", "song", "song", "starter", "starter", "mine"])) \(one(["1", "1", "2"]))"
        let settings = ["picks \(song)", "capos \(song)", "sizes \(song)", "marks \(song)", "marks \(song)"]
        if song.hasPrefix("starter") { return one(settings) }
        return one(
            settings + [
                "jots \(song) line \(one(["1", "2"]))", "jots \(song) line \(one(["1", "2"]))", "unjots \(song) line 1", "draws \(song)", "erases \(song)",
            ])
    }

    /// Anna's second phone, which changes only her own things.
    private mutating func third() -> String {
        one([
            "C signs in anna", "C signs in anna", "C plays-alone", "C \(own())", "C \(own())", "C \(own())", "C \(own())", "C light", "C light", "C full",
            "C offline", "C online", "C shows songbook", "C hides songbook", "C loses the answer", "C light held \(one(["saving", "reading"]))", "C hears",
            "C reopens", "C switches", "C \(one(["signs out", "signs out and erases", "loses-sign-in"]))", "C signs in \(one(["anna", "ben", "cas"]))",
        ])
    }

    private mutating func any() -> String {
        if chance(18) { return third() }
        if chance(18) { return "\(phone()) \(one([own(), own(), own(), own(), "shows songbook", "shows songbook", "hides songbook", "adds mine"]))" }
        let phone = phone()
        switch Int.random(in: 0..<100, using: &dice) {
        case ..<41: return "\(phone) \(change())"
        case ..<58: return "\(phone) \(one(["light", "light", "full"]))"
        case ..<62: return "\(phone) offline"
        case ..<68: return "\(phone) online"
        case ..<69: return "\(one(["anna", "ben", "cas"])) \(one(["marks", "unmarks"])) away \(n())"
        case ..<70: return "owner \(one(["blocks", "unblocks", "unblocks"])) \(group())"
        case ..<71: return "dana \(one(["removes ben", "removes anna", "keeps post 1"])) \(group())"
        case ..<72: return "\(phone) \(one(["leaves held", "hears of leaving", "hears of leaving"]))"
        case ..<73: return "\(phone) \(one(["stops leading", "hears nothing"]))"
        case ..<76: return "\(phone) loses the answer"
        case ..<80: return "\(phone) light held \(one(["saving", "reading"]))"
        case ..<84: return "\(phone) hears"
        case ..<87: return "\(phone) switches"
        case ..<88: return "\(phone) reopens"
        case ..<91: return "\(phone) \(one(["keeps song mine", "keeps song theirs", "resends date", "discards date", "retries post \(n())"]))"
        case ..<95: return one(["dana promotes", "dana demotes"]) + " \(one(["anna", "ben"])) \(group())"
        case ..<97: return "cas \(one(["joins", "leaves"])) \(group())"
        case ..<98: return "\(phone) \(one(["leaves", "joins grace", "joins hope"]))"
        case ..<99: return "\(phone) \(one(["signs out", "signs out and erases", "loses-sign-in"]))"
        default: return "\(phone) signs in \(one(["anna", "ben", "cas"]))"
        }
    }

    /// The shapes faults came in before: a change that waits while something else about it moves.
    private mutating func story() -> [String] {
        if chance(35) { return ownStory() }
        let (me, other) = chance(50) ? ("A", "B") : ("B", "A")
        let mine = me == "A" ? "anna" : "ben"
        let kind = one(["song", "date", "setlist", "event", "post", "people", "shared"])
        let group = group()
        let read = one(["light", "full"])
        switch Int.random(in: 0..<17, using: &dice) {
        // The role changes under a change that waits.
        case 0: return ["\(me) offline", "\(me) \(change(of: kind))", "dana demotes \(mine) \(group)", "\(me) online", "\(me) \(read)", "\(me) full"]
        // Two people change the same kind of thing, one of them unheard.
        case 1:
            return [
                "\(me) offline", "\(me) \(change(of: kind))", "\(other) \(change(of: kind))", "\(other) \(read)", "\(me) online", "\(me) \(read)",
                "\(other) \(read)",
            ]
        // The answer to a change is lost, and somebody else goes on from it.
        case 2:
            return [
                "\(me) loses the answer", "\(me) \(change(of: kind))", "\(me) light", "\(other) \(read)", "\(other) \(change(of: kind))", "\(other) light",
                "\(me) \(read)",
            ]
        // Something changes while an answer is on its way.
        case 3:
            return [
                "\(me) \(change(of: kind))", "\(me) light held \(one(["saving", "reading"]))", "\(me) \(change(of: kind))", "\(other) \(change(of: kind))",
                "\(other) light",
                "\(me) hears", "\(me) \(read)",
            ]
        // Somebody joins and is given a part.
        case 4: return ["cas joins \(group)", "\(other) full", "\(other) assigns date \(n()) cas", "\(other) \(read)", "\(me) light", "\(me) full"]
        // The role changes with nothing waiting.
        case 5:
            return [
                "dana \(one(["promotes", "demotes"])) \(mine) \(group)", "\(other) \(change(of: "date"))", "\(other) \(read)", "\(me) \(read)",
                "\(me) switches",
            ]
        // The other group changes while it is closed, and is opened with no connection.
        case 6:
            return [
                "\(me) switches", "\(me) switches", "\(other) \(change(of: kind))", "\(other) \(read)", "\(me) full", "\(me) offline", "\(me) switches",
                "\(me) online",
            ]
        // The person leaves or signs out with changes waiting, and comes back.
        case 7:
            let g = group
            return one(["leave", "sign"]) == "leave"
                ? ["\(me) \(change(of: kind))", "\(me) leaves", "\(other) \(change(of: kind))", "\(other) \(read)", "\(me) joins \(g)", "\(me) full"]
                : [
                    "\(me) \(change(of: kind))", "\(me) \(one(["signs out", "signs out and erases", "loses-sign-in"]))", "\(other) \(change(of: kind))",
                    "\(other) \(read)",
                    "\(me) signs in \(one([mine, mine, "cas"]))", "\(me) full",
                ]
        // The app's owner blocks the group for a while.
        case 8:
            return [
                "\(me) switches", "owner blocks \(group)", "\(me) \(change(of: one([kind, "shared"])))", "\(me) light", "\(other) \(change(of: kind))",
                "owner unblocks \(group)", "\(other) full", "\(me) full",
            ]
        // A list that is saved whole changes on two phones between their reads.
        case 9:
            return [
                "\(me) full", "\(mine) \(one(["marks", "unmarks"])) away \(n())", "\(me) \(one(["marks", "unmarks"])) away \(n())", "\(me) \(read)",
                "\(me) full",
            ]
        case 10:
            return [
                "\(other) \(one(["adds part", "adds part cello", "removes part 2"]))",
                "\(me) \(one(["adds part", "adds part Cello", "removes part 3"]))", "\(other) light", "\(me) \(read)",
                "\(other) full",
            ]
        // Somebody without the app is added again after the answer was lost, also once another leader changed them, and is given a part.
        case 11:
            return [
                "\(me) loses the answer", "\(me) adds person", "\(other) full", "\(me) \(one(["light", "offline"]))", "\(me) online",
                "\(other) \(one(["light", "renames person 1", "links person 1 dana"]))", "\(me) adds person again",
                "\(other) \(one(["assigns date 1 person 1", "links person 1 cas", "removes person 1"]))", "\(me) assigns date 1 person 1", "\(other) light",
                "\(me) \(read)",
            ]
        // The answer to a leave comes after the person is in the group again, or a leader took them out while a change of theirs waits.
        case 12:
            let g = group
            return ["\(me) \(change(of: kind))", one(["\(me) leaves held", "dana removes \(mine) \(g)"]), "\(me) \(read)", "\(me) joins \(g)"]
                + ["\(me) \(change())", "\(me) hears of leaving", "\(me) full"]
        // The end of a live set is slow on its way, and its leader leads again.
        case 13:
            return [
                "\(me) leads date 1", "\(me) stops leading", "\(me) light held saving", "\(me) leads date 1", "\(me) hears\(one(["", " nothing"]))",
                "\(me) light",
                "\(me) stops leading", "\(me) \(read)",
            ]
        // A post is reported, and a leader decides on it.
        case 14:
            return [
                "\(me) reports post 1", "\(me) light", "\(other) full", "\(other) \(one(["keeps", "rejects"])) post 1",
                "\(me) \(one(["keeps", "rejects"])) post 1",
                "\(other) light", "\(me) full",
            ]
        // The server ends a sign-in while a list of theirs waits, and the next person on the phone has a list of their own.
        case 15:
            return [
                "cas joins \(group)", "cas marks away \(n())", "\(mine) marks away \(n())", "\(me) full",
                "\(me) \(one(["marks", "unmarks"])) away \(n())", "\(me) loses-sign-in", "\(me) signs in cas",
                "\(me) \(one(["marks", "unmarks"])) away \(n())", "\(me) \(read)",
            ]
        // The app is closed in the middle of a round.
        default:
            return [
                "\(me) \(change(of: kind))", "\(me) light held \(one(["saving", "reading"]))", "\(me) reopens", "\(me) \(change(of: kind))", "\(me) \(read)",
                "\(other) \(read)",
            ]
        }
    }

    /// One person's two phones, or one phone's two people.
    private mutating func ownStory() -> [String] {
        let (me, other) = chance(50) ? ("A", "C") : ("C", "A")
        let place = one(["song", "song", "starter"])
        let start = ["C signs in anna"] + (place == "starter" ? ["A shows songbook", "A light", "C shows songbook"] : [])
        switch Int.random(in: 0..<5, using: &dice) {
        // One phone has not read what the other changed when it changes something itself.
        case 0:
            return start + [
                "\(me) offline", "\(other) \(own(on: place))", "\(other) light", "\(me) \(own(on: place))", "\(me) online", "\(me) light", "\(other) light",
            ]
        // Both change while an answer is on its way.
        case 1:
            return start + [
                "\(me) \(own(on: place))", "\(me) light held \(one(["saving", "reading"]))", "\(me) \(own(on: place))", "\(other) \(own(on: place))",
                "\(other) light", "\(me) hears", "\(me) light",
            ]
        // The answer to a change is lost, and the other phone goes on from it.
        case 2:
            return start + [
                "\(me) \(own(on: place))", "\(me) loses the answer", "\(me) light", "\(other) light", "\(other) \(own(on: place))", "\(other) light",
                "\(me) light",
            ]
        // A Just me player sets something and signs in, where the server may hold something already.
        case 3:
            return [
                "A shows songbook", "A \(own(on: "starter"))", "A light", "C plays-alone", "C shows songbook", "C \(own(on: "starter"))",
                "C \(own(on: "starter"))",
                "C signs in \(one(["anna", "anna", "cas"]))", "C light",
            ]
        // The person signs out, goes on alone, and somebody signs in.
        default:
            return [
                "C plays-alone", "C signs in anna", "C shows songbook", "C \(own())",
                "C \(one(["signs out", "signs out", "signs out and erases", "loses-sign-in"]))",
                "C \(own(on: "starter"))", "C \(one(["hides songbook", "shows songbook", "marks starter 1"]))", "C signs in \(one(["anna", "anna", "cas"]))",
                "C light",
            ]
        }
    }
}
