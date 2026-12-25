import Foundation

/// The word filter for feed posts and announcements (PRD 6.1 G, App Store rule 1.2). It holds back a post that contains a filtered
/// word before it is sent; the server applies the same rule to a post that slips past. Whole words only, so a harmless word that holds
/// a filtered one inside it (a place name, "class") is never held back.
public enum WordFilter: Sendable {
    /// What the person sees when a post is held back. It names no word, so the filter is no guide to what slips through.
    public static var message: String { String(localized: "This post has a word that is not allowed in a group feed. Change it and try again.") }

    /// What a leader sees when a church event's title, place or note is held back: the church sees all three.
    public static var eventMessage: String { String(localized: "This event has a word that is not allowed. Change it and try again.") }

    /// What the person sees when a name is held back (PLS-569): a name shows in every group's lists and feed, as a post does.
    public static var nameMessage: String { String(localized: "This name has a word that is not allowed in a group. Change it and try again.") }

    /// English and Dutch profanity and slurs, in lower case without accents. A word is one run of letters.
    public static let words: Set<String> = [
        "fuck", "fucker", "fucking", "motherfucker", "shit", "bullshit", "bitch", "bastard", "asshole", "arsehole", "cunt", "dick",
        "dickhead", "pussy", "slut", "whore", "wanker", "twat", "prick", "nigger", "nigga", "faggot", "fag", "retard", "retarded",
        "kut", "klootzak", "tering", "tyfus", "kanker", "kankerhoer", "hoer", "slet", "lul", "eikel", "godverdomme", "neuken", "flikker",
    ]

    private static let squeezedWords = Set(words.map(squeeze))

    /// Digits and symbols people put in for letters to get past a filter.
    private static let lookalikes: [Character: Character] = ["0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", "$": "s"]

    /// True when the text holds a filtered word.
    public static func isFiltered(_ text: String) -> Bool {
        for token in tokens(of: text) {
            if words.contains(token) { return true }
            // A word stretched out to dodge the filter ("fuuuck") is the word, but only if it contains 3+ identical letters.
            if hasTripleLetters(token) {
                let squeezed = squeeze(token)
                if squeezedWords.contains(squeezed) { return true }
            }
        }
        return false
    }

    /// The words of the text, lower case, without accents and with look-alike symbols turned back into letters.
    private static func tokens(of text: String) -> [String] {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
        var out: [String] = []
        var current = ""
        for ch in folded {
            let c = lookalikes[ch] ?? ch
            if c.isLetter {
                current.append(c)
            } else if !current.isEmpty {
                out.append(current)
                current = ""
            }
        }
        if !current.isEmpty { out.append(current) }
        return out
    }

    /// True when the token contains a run of three or more identical letters.
    private static func hasTripleLetters(_ token: String) -> Bool {
        var count = 1
        var lastChar: Character?
        for ch in token {
            if ch == lastChar {
                count += 1
                if count >= 3 { return true }
            } else {
                count = 1
                lastChar = ch
            }
        }
        return false
    }

    /// Runs of the same letter cut to one, then each filtered word cut the same way is compared.
    private static func squeeze(_ token: String) -> String {
        var out = ""
        for ch in token where out.last != ch { out.append(ch) }
        return out
    }
}
