//
//  Refit.swift
//  Parallax
//
//  Changing ship class in a game (SSS-288), kept free of UI so it can be
//  tested:
//
//  - RefitRules: whether the RT menu's Refit wedge opens the ship picker,
//    or what it says instead, and how a server's reply reads in plain words,
//  - RefitPickerCursor: which ship the picker has lit,
//  - StickStepper: one step per push of a stick or D-pad.
//
//  The classic server's rules (do_refit in ntserv/interface.c): orbit your
//  own team's home planet, or dock at your own team's starbase (but not to
//  become a starbase); shields and fuel at least three quarters full; damage
//  no more than three quarters (a quarter with LAME_REFIT=0); no armies
//  aboard; a starbase also needs rank, players and planets. The refusal
//  comes back as an SP_WARNING, the go-ahead as "You are being transported
//  to your new vessel", and the change takes 50 updates (5 seconds).
//
//  NetrekServerLib, which runs missions and Skirmish, refits only in orbit
//  of the player's home planet, wants damage no more than a quarter and two
//  kills for a starbase, and answers with an SP_MESSAGE from the server.
//

import Foundation
import NetrekProtocol

/// What the client knows about the player's ship when Refit is picked.
struct RefitSituation: Equatable {
    var alive = false
    var team: Team = .independent
    /// The planet the ship is orbiting, or nil when it isn't in orbit.
    var orbiting: RefitPlanet?
    /// Docked at a starbase. A ship can only dock at its own team's.
    var docked = false
    var armies = 0
    /// Shields, fuel and damage as fractions of the class's maximum.
    var shieldFraction = 0.0
    var fuelFraction = 0.0
    var damageFraction = 0.0
    /// A change is already under way (the server's refitting flag, or one
    /// asked for a moment ago).
    var refitting = false
    /// The game runs on the built-in server (a mission or Skirmish).
    var builtInServer = false
}

/// The planet a ship orbits, as the server described it.
struct RefitPlanet: Equatable {
    var id: Int
    /// PLHOME (0x100) in SP_PLANET's flags. NetrekServerLib never sets it.
    var homeFlag: Bool
    var owner: Team
}

enum RefitAvailability: Equatable {
    /// The picker opens with these classes.
    case allowed([ShipType])
    /// The wedge says this instead.
    case unavailable(String)
}

/// How the server answered a refit.
enum RefitReply: Equatable {
    case accepted
    case refused(String)
}

enum RefitRules {
    /// The six classes a player can fly, in the order the Ships page shows.
    static let flyable: [ShipType] = [.scout, .destroyer, .cruiser, .battleship, .assault, .starbase]

    static let orbitHome = "Orbit your home planet to change ship"

    /// Shields and fuel must be at least this full.
    static let minimumShieldsAndFuel = 0.75

    /// The most damage a ship may have and still be taken back: the classic
    /// server's default (LAME_REFIT=1), and NetrekServerLib's quarter.
    static func maximumDamage(builtInServer: Bool) -> Double {
        builtInServer ? 0.25 : 0.75
    }

    /// Each team's home planet in the classic galaxy: Earth, Rome, Kazari
    /// (Klingus) and Orion, the first of each team's ten planets.
    static func homePlanetID(of team: Team) -> Int? {
        switch team {
        case .federation: return 0
        case .roman: return 10
        case .kazari: return 20
        case .orion: return 30
        case .independent, .ogg: return nil
        }
    }

    /// The team whose space a planet is in: the classic galaxy gives each
    /// team ten planets, Federation 0 to 9, Romans 10 to 19 and so on. A
    /// home planet keeps its team when captured, as its pl_flags team bits do.
    static func region(of planetID: Int) -> Team? {
        switch planetID / 10 {
        case 0 where planetID >= 0: return .federation
        case 1: return .roman
        case 2: return .kazari
        case 3: return .orion
        default: return nil
        }
    }

    /// Whether `planet` is where `team` refits. The classic server's
    /// do_refit wants PLHOME (sent in SP_PLANET's flags) on a planet of the
    /// team's own space, whoever holds it now. NetrekServerLib sends no home
    /// flag; it refits at the player's homeworld, which missions and Skirmish
    /// set to the team's home planet.
    static func isHome(_ planet: RefitPlanet, of team: Team, builtInServer: Bool) -> Bool {
        if builtInServer { return planet.id == homePlanetID(of: team) }
        return planet.homeFlag && region(of: planet.id) == team
    }

    /// Whether Refit opens the picker, and with which classes, or why not.
    /// Where the ship is comes first, as on the server.
    static func availability(_ situation: RefitSituation) -> RefitAvailability {
        guard situation.alive else { return .unavailable("Wait for your ship to launch") }
        guard !situation.refitting else { return .unavailable("Changing ship, one moment") }

        let atHome = situation.orbiting.map { isHome($0, of: situation.team, builtInServer: situation.builtInServer) }
            ?? false
        let ships: [ShipType]
        if atHome {
            ships = flyable
        } else if situation.docked && situation.orbiting == nil {
            // The classic server refits at a friendly starbase too, though
            // not into another starbase. NetrekServerLib doesn't.
            guard !situation.builtInServer else {
                return .unavailable(orbitHome + " (starbase refits are online only)")
            }
            ships = flyable.filter { $0 != .starbase }
        } else {
            return .unavailable(orbitHome)
        }

        let maximumDamage = maximumDamage(builtInServer: situation.builtInServer)
        if situation.shieldFraction < minimumShieldsAndFuel || situation.fuelFraction < minimumShieldsAndFuel
            || situation.damageFraction > maximumDamage {
            return .unavailable("Repair and refuel first: shields and fuel at \(percent(minimumShieldsAndFuel)), "
                                + "damage under \(percent(maximumDamage))")
        }
        guard situation.armies == 0 else { return .unavailable("Beam your armies down first") }
        return .allowed(ships)
    }

    private static func percent(_ fraction: Double) -> String {
        "\(Int((fraction * 100).rounded()))%"
    }

    /// The server's answer to a refit, in plain words, or nil when the text
    /// is some other message. Covers the classic server's warnings and
    /// NetrekServerLib's messages.
    static func reply(to text: String) -> RefitReply? {
        // A player's message ("F2->FED ...") is never the server's answer,
        // whatever it says. Server lines carry no player header.
        guard ChatSender.slot(in: text) == nil else { return nil }
        let lower = text.lowercased()
        func has(_ phrase: String) -> Bool { lower.contains(phrase) }

        if has("transported to your new vessel") { return .accepted }
        if has("must orbit home planet or dock") || has("home planet to apply for command reassignment")
            || has("orbiting your homeworld to change") {
            return .refused(orbitHome + ".")
        }
        if has("must dock your starbase") { return .refused("Dock at your own team's starbase to change ship.") }
        if has("can only refit to starbase") { return .refused("A starbase can only be picked at your home planet.") }
        if has("refuses to accept a ship in this condition") {
            return .refused("Central Command won't take a damaged ship. Repair and refuel first.")
        }
        if has("beam your armies down") { return .refused("Beam your armies down first.") }
        if has("side already has a starbase") || has("team already has a starbase")
            || (has("your side already has") && has("starbases")) {
            return .refused("Your team already has a starbase.")
        }
        if has("hasn't been designed yet") { return .refused("This server doesn't allow that ship.") }
        if has("not capable of defending such an expensive ship") {
            return .refused("Your team needs at least 4 players for a starbase.")
        }
        if has("economy cannot support") { return .refused("Your team needs more planets for a starbase.") }
        if has("kills to be reassigned to a starbase") {
            return .refused("You need 2 kills in this life to fly a starbase.")
        }
        if let notYet = text.range(of: "not constructed yet", options: .caseInsensitive) {
            // The minutes follow the phrase; a header before it may hold a slot number.
            let minutes = text[notYet.upperBound...].split { !$0.isNumber }.first.map(String.init) ?? "a few"
            return .refused("Your team's starbase isn't built yet: \(minutes) minutes to go.")
        }
        let rankOrOffense = text.range(of: "You need a rank of ", options: .caseInsensitive)
            ?? text.range(of: "You need an offense of ", options: .caseInsensitive)
        if let start = rankOrOffense, has("or higher to command") {
            // Rank and offense: the server's own numbers, as a sentence.
            var sentence = String(text[start.lowerBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if sentence.hasSuffix("!") { sentence.removeLast() }
            if !sentence.hasSuffix(".") { sentence += "." }
            return .refused(sentence)
        }
        return nil
    }
}

/// The ship lit in the picker.
struct RefitPickerCursor: Equatable {
    let ships: [ShipType]
    private var index: Int

    /// Starts on the ship flown now, if the picker offers it.
    init(ships: [ShipType], current: ShipType?) {
        self.ships = ships
        index = current.flatMap { ships.firstIndex(of: $0) } ?? 0
    }

    var ship: ShipType? { ships.indices.contains(index) ? ships[index] : nil }

    /// One step left (-1) or right (+1), stopping at the ends.
    mutating func move(by step: Int) {
        guard !ships.isEmpty else { return }
        index = min(max(index + step, 0), ships.count - 1)
    }

    /// A tap, click or focus on a ship lights it.
    mutating func select(_ ship: ShipType) {
        if let found = ships.firstIndex(of: ship) { index = found }
    }
}

/// One step for each push of a stick or D-pad axis: past half way steps,
/// and it must come back near the centre before it steps again.
struct StickStepper {
    static let stepAbove: Float = 0.5
    static let rearmBelow: Float = 0.3

    private var armed: Bool

    /// A stick already pushed when the picker opens steps only once it has
    /// been let back.
    init(startingAt value: Float = 0) {
        armed = abs(value) < Self.rearmBelow
    }

    /// The axis moved to `value` (-1 to 1). Returns -1, 0 or +1.
    mutating func update(_ value: Float) -> Int {
        if abs(value) < Self.rearmBelow {
            armed = true
            return 0
        }
        guard armed, abs(value) >= Self.stepAbove else { return 0 }
        armed = false
        return value > 0 ? 1 : -1
    }
}

extension RefitRules {
    /// The first server answer among new message lines, skipping chat and
    /// anything else, so a player's line can't stand in for the real reply.
    static func firstReply(in lines: [String]) -> RefitReply? {
        lines.lazy.compactMap { reply(to: $0) }.first
    }
}

/// What a key on the Mac's map does (PointingNSHostingView.keyDown). With
/// the refit picker open, Escape cancels it, Return changes ship, the
/// arrows pick and COW's refit letters change straight to a ship (s d c b
/// a o, SSS-344), instead of Escape opening the pause menu.
enum RefitMapKey: Equatable {
    case cancelPicker
    case choose
    case move(Int)
    case chooseShip(ShipType)
    case pauseMenu
    case game

    static let escape: UInt16 = 53
    static let returnKey: UInt16 = 36
    static let enter: UInt16 = 76
    static let leftArrow: UInt16 = 123
    static let rightArrow: UInt16 = 124

    /// COW's refit letters.
    static let shipLetters: [Character: ShipType] = [
        "s": .scout, "d": .destroyer, "c": .cruiser, "b": .battleship, "a": .assault, "o": .starbase,
    ]

    static func action(keyCode: UInt16, characters: String? = nil, pickerOpen: Bool) -> RefitMapKey {
        guard pickerOpen else { return keyCode == escape ? .pauseMenu : .game }
        switch keyCode {
        case escape: return .cancelPicker
        case returnKey, enter: return .choose
        case leftArrow: return .move(-1)
        case rightArrow: return .move(1)
        default:
            if let typed = characters?.lowercased(), typed.count == 1, let letter = typed.first,
               let ship = shipLetters[letter] {
                return .chooseShip(ship)
            }
            return .game
        }
    }
}
