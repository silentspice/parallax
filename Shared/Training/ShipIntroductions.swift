//
//  ShipIntroductions.swift
//  Parallax
//
//  Which ship classes the player has met (SSS-271). A mission briefing
//  shows the "New ship" card until the player launches a mission in that
//  class; after that it offers only an "About this ship" button.
//

import Foundation
import NetrekProtocol

struct ShipIntroductions {
    static let storageKey = "IntroducedShipClasses"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private var introduced: Set<Int> {
        Set(defaults.array(forKey: Self.storageKey) as? [Int] ?? [])
    }

    /// True until the player has flown a mission in this class.
    func isNew(_ ship: ShipType) -> Bool {
        !introduced.contains(ship.rawValue)
    }

    /// Records the class as met. Returns true the first time, false after.
    @discardableResult
    func markIntroduced(_ ship: ShipType) -> Bool {
        var classes = introduced
        guard classes.insert(ship.rawValue).inserted else { return false }
        defaults.set(classes.sorted(), forKey: Self.storageKey)
        return true
    }

    /// Forgets every class, so each shows as new again.
    func reset() {
        defaults.removeObject(forKey: Self.storageKey)
    }
}
