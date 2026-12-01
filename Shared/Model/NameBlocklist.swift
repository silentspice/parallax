//
//  NameBlocklist.swift
//  Parallax
//
//  A short list of slurs and obvious abuse that can't be a player's name
//  (SSS-286). Other players see the name, so it is content we publish too.
//  This is a light check, not a filter for everything: servers have their
//  own rules, and players can still mute and report (SSS-285).
//
//  Matching is loose: case, look-alike digits and symbols (0 for o, 1 or l
//  for i, 3 for e, 4 or @ for a, 5 or $ for s, 7 or + for t), repeated
//  letters and anything between the letters are ignored. Words that hide
//  inside ordinary words ("grape", "torpedo", "Peacock") only match as a
//  whole word, so ordinary names still pass.
//
//  Folding can turn a real word into a listed one ("Niger"), so a few real
//  words are always allowed, but only spelled exactly (any case), so a
//  look-alike spelling of the slur still matches.
//
//  Keep the list short. Tests read it from here and never print a word.
//

import Foundation

enum NameBlocklist {
    /// Matched anywhere in the name.
    static let anywhere: [String] = [
        "nigger", "nigga", "faggot", "retard", "tranny", "wetback", "raghead", "towelhead", "beaner", "chink",
        "cunt", "whore", "slut", "bitch", "twat", "fuck", "shit", "asshole", "penis", "vagina", "pussy",
        "porn", "molest", "hitler",
    ]

    /// Matched only as a whole word of the name, or the whole name.
    static let wholeWord: [String] = [
        "fag", "kike", "spic", "coon", "gook", "dyke", "jap", "homo", "nazi", "dick", "cock", "cum", "tits",
        "anal", "ass", "rape", "rapist", "pedo", "wank",
    ]

    /// Real words that fold into a listed one, allowed only as typed.
    static let alwaysAllowed: Set<String> = ["niger", "nigeria", "nigerian", "nigerien", "niagara"]

    private static let foldedAnywhere = anywhere.map(folded)
    private static let foldedWholeWord = Set(wholeWord.map(folded))

    static func matches(_ name: String) -> Bool {
        // Allowed words are checked before folding, then left out.
        let kept = words(of: name).filter { !alwaysAllowed.contains($0.lowercased()) }
        let whole = folded(kept.joined(separator: " "))
        guard !whole.isEmpty else { return false }
        if foldedAnywhere.contains(where: { whole.contains($0) }) { return true }
        if foldedWholeWord.contains(whole) { return true }
        return kept.contains { foldedWholeWord.contains(folded($0)) }
    }

    private static let lookAlikes: [Character: Character] = [
        "0": "o", "1": "i", "l": "i", "!": "i", "|": "i", "3": "e", "4": "a", "@": "a",
        "5": "s", "$": "s", "7": "t", "+": "t",
    ]

    /// Lowercased, look-alikes swapped for their letters, everything but
    /// letters dropped and each run of one letter cut to one.
    static func folded(_ text: String) -> String {
        var result = ""
        for character in text.lowercased() {
            let letter = lookAlikes[character] ?? character
            guard letter.isASCII, letter.isLetter else { continue }
            if result.last != letter { result.append(letter) }
        }
        return result
    }

    /// The name split at spaces and punctuation that isn't a look-alike.
    private static func words(of name: String) -> [String] {
        name.split { !($0.isLetter || $0.isNumber || lookAlikes[$0] != nil) }.map(String.init)
    }
}
