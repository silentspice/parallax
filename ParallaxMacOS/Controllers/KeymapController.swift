//
//  KeymapController.swift
//  Parallax
//
//  Created by Darrell Root on 3/8/19.
//  Copyright © 2019 Network Mom LLC. All rights reserved.
//

import Foundation
import SwiftUI
import NetrekProtocol

enum Control: String, CaseIterable {
    case zeroKey = "0 key"
    case oneKey = "1 key"
    case twoKey = "2 key"
    case threeKey = "3 key"
    case fourKey = "4 key"
    case fiveKey = "5 key"
    case sixKey = "6 key"
    case sevenKey = "7 key"
    case eightKey = "8 key"
    case nineKey = "9 key"
    case spacebarKey = "spacebar key"
    case rightParenKey = ") key"
    case leftParenKey = "( key"
    case exclamationMarkKey = "! key"
    case atKey = "@ key"
    case percentKey = "% key"
    case poundKey = "# key"
    case lessThanKey = "< key"
    case greaterThanKey = "> key"
    case rightBracketKey = "] key"
    case leftBracketKey = "[ key"
    case leftMouse = "left mouse button"
    case otherMouse = "center mouse button"
    case rightMouse = "right mouse button"
    /// For a mouse or trackpad with no middle button (SSS-346).
    case optionLeftMouse = "option left mouse button"
    case leftCurly = "{ key"
    case rightCurly = "} key"
    case underscore = "_ key"
    case carrot = "^ key"
    case dollar = "$ key"
    case semicolon = "; key"
    case aKey = "a key"
    case bKey = "b key"
    case cKey = "c key"
    case dKey = "d key"
    case eKey = "e key"
    case fKey = "f key"
    case gKey = "g key"
    case hKey = "h key"
    case iKey = "i key"
    case jKey = "j key"
    case kKey = "k key"
    case lKey = "l key"
    case mKey = "m key"
    case nKey = "n key"
    case oKey = "o key"
    case pKey = "p key"
    case qKey = "q key"
    case rKey = "r key"
    case sKey = "s key"
    case tKey = "t key"
    case uKey = "u key"
    case vKey = "v key"
    case wKey = "w key"
    case xKey = "x key"
    case yKey = "y key"
    case zKey = "z key"
    case AKey = "A key"
    case BKey = "B key"
    case CKey = "C key"
    case DKey = "D key"
    case EKey = "E key"
    case FKey = "F key"
    case GKey = "G key"
    case HKey = "H key"
    case IKey = "I key"
    case JKey = "J key"
    case KKey = "K key"
    case LKey = "L key"
    case MKey = "M key"
    case NKey = "N key"
    case OKey = "O key"
    case PKey = "P key"
    case QKey = "Q key"
    case RKey = "R key"
    case SKey = "S key"
    case TKey = "T key"
    case UKey = "U key"
    case VKey = "V key"
    case WKey = "W key"
    case XKey = "X key"
    case YKey = "Y key"
    case ZKey = "Z key"
    case asteriskKey = "* key"

    // MARK: Control keys for distress calls (SSS-348)
    // Named as Keyboard Controls shows them. COW's default Control keys.
    case controlTKey = "Control-T key"
    case controlOKey = "Control-O key"
    case controlBKey = "Control-B key"
    case controlCKey = "Control-C key"
    case controlEKey = "Control-E key"
    case controlPKey = "Control-P key"
    case controlMKey = "Control-M key"
    case controlLKey = "Control-L key"
    case controlFKey = "Control-F key"
    case controlNKey = "Control-N key"
    case controlHKey = "Control-H key"
    case controlShiftTKey = "Control-Shift-T key"
    case controlShiftOKey = "Control-Shift-O key"
    case controlShiftBKey = "Control-Shift-B key"
    case controlShiftCKey = "Control-Shift-C key"
    case controlOneKey = "Control-1 key"
    case controlTwoKey = "Control-2 key"
    case controlThreeKey = "Control-3 key"
    case controlFourKey = "Control-4 key"
    case controlFiveKey = "Control-5 key"
    case controlSixKey = "Control-6 key"
    case controlSevenKey = "Control-7 key"
    case controlEightKey = "Control-8 key"
    case controlNineKey = "Control-9 key"
    case controlZeroKey = "Control-0 key"
    case controlAtKey = "Control-@ key"
    case controlPoundKey = "Control-# key"

    /// The control a key press is (SSS-348). With Control held the typed
    /// character is a control code, so the key is read without modifiers
    /// (Shift still counts); otherwise it is the character typed.
    static func forKeyPress(characters: String?, ignoringModifiers: String?, control: Bool) -> Control? {
        guard control else { return characters?.first.flatMap(forKey) }
        guard let key = ignoringModifiers, key.count == 1 else { return nil }
        let shift = key.first?.isUppercase == true ? "Shift-" : ""
        return Control(rawValue: "Control-\(shift)\(key.uppercased()) key")
    }

    enum MouseButton { case left, right, other }

    /// The control a click is. Option-click is its own (the laser, for a
    /// mouse or trackpad with no middle button, SSS-346); Control-click is
    /// the Mac's right-click, so it steers.
    static func forMouseDown(_ button: MouseButton, option: Bool, control: Bool) -> Control {
        switch button {
        case .left where control: return .rightMouse
        case .left where option: return .optionLeftMouse
        case .left: return .leftMouse
        case .right: return .rightMouse
        case .other: return .otherMouse
        }
    }

    /// The control a drag repeats: a stream of torpedoes, as before. An
    /// Option-drag repeats nothing, so the laser fires once per click.
    static func forMouseDrag(_ button: MouseButton, option: Bool) -> Control? {
        if button == .left && option { return nil }
        return .leftMouse
    }

    /// The key a typed character is, or nil for one with no command.
    static func forKey(_ character: Character) -> Control? {
        keysByCharacter[character]
    }

    private static let keysByCharacter: [Character: Control] = {
        var keys: [Character: Control] = [:]
        for control in Control.allCases where control.rawValue.hasSuffix(" key") {
            let name = control.rawValue.dropLast(4)
            if name == "spacebar" {
                keys[" "] = control
            } else if name.count == 1, let character = name.first {
                keys[character] = control
            }
        }
        return keys
    }()
}

enum Command: String, CaseIterable {
    case speedZero = "Set speed 0"
    case speedOne = "Set speed 1"
    case speedTwo = "Set speed 2"
    case speedThree = "Set speed 3"
    case speedFour = "Set speed 4"
    case speedFive = "Set speed 5"
    case speedSix = "Set speed 6"
    case speedSeven = "Set speed 7"
    case speedEight = "Set speed 8"
    case speedNine = "Set speed 9"
    case speedTen = "Set speed 10"
    case speedEleven = "Set speed 11"
    case speedTwelve = "Set speed 12"
    case speedMax = "Set speed maximum"
    case speedHalf = "Set speed half"
    case speedDecrease = "Decrease speed 1"
    case speedIncrease = "Speed increase 1"
    case setCourse = "Set course"
    case beamUp = "Beam up armies"
    case beamDown = "Beam down armies"
    case bomb = "Bomb"
    case bombOn = "Bomb (never stops bombing)"
    case cloak = "Toggle cloak"
    case cloakUp = "Activate cloak"
    case cloakDown = "Deactivate cloak"
    case coup = "Coup own home planet"
    case detOwn = "Detonate own torpedoes"
    case detEnemy = "Detonate enemy torpedoes"
    case dockingPermission = "Docking Permission Toggle"
    case fireTorpedo = "Fire torpedo"
    case firePlasma = "Fire plasma"
    case fireLaser = "Fire laser"
    case information = "Information"
    /// COW's I: login, rank, hours and record of the ship under the pointer, or your own (SSS-356).
    case extendedInformation = "Extended information"
    /// COW's h: Help > Keyboard Controls (SSS-356).
    case keyboardControls = "Show keyboard controls"
    case lockDestination = "Lock onto Destination"
    case lockStarbasePlanet = "Lock onto starbase or Planet"
    case lowerShields = "Lower shields"
    case nothing = "Nothing"
    case orbit = "Orbit"
    /// COW's o: asks to orbit and never breaks orbit (SSS-342).
    case orbitOn = "Orbit (never breaks orbit)"
    case pressorBeam = "Pressor beam toggle"
    case pressorOn = "Pressor beam on"
    case raiseShields = "Raise shields"
    case refit = "Refit (change ship at your home planet)"
    case repair = "Repair"
    case repairOn = "Repair (never stops repairing)"
    case toggleShields = "Toggle shields"
    case tractorPressorOff = "Tractor and pressor beams off"
    case tractorBeam = "Tractor beam toggle"
    case tractorOn = "Tractor beam on"
    /// COW's T and y: with either beam on, both go off; else this beam
    /// goes on the ship under the pointer.
    case tractorOrBeamsOff = "Tractor beam, or beams off"
    case pressorOrBeamsOff = "Pressor beam, or beams off"
    /// COW's q: self destruct and leave the server at once.
    case quitGame = "Self destruct and leave the server"
    /// Shift-Q: self destruct, then leave once the ship is gone. A classic
    /// server gives no new ship after a self destruct (SSS-386).
    case selfDestruct = "Self destruct, then leave the server"
    case practiceRobot = "Send in practice robot"
    /// COW's m: the message field takes the keys (SSS-345).
    case message = "Write a message"
    // COW's L, P and U: the in-game lists (SSS-350, SSS-351).
    case playerList = "Show or hide the player list"
    case planetList = "Open or close the planet list"
    case rankList = "Open or close the rank list"

    // MARK: Distress calls (SSS-348)
    // RCD calls to your team, about what is under the pointer. The
    // controller's quick menu will share this list (SSS-289).
    case distressHelp = "Distress: help me"
    case distressCarrying = "Distress: armies I carry"
    case distressTaking = "Distress: taking the planet"
    case distressOgg = "Distress: help attack the ship"
    case distressBomb = "Distress: help bomb the planet"
    case distressSpaceControl = "Distress: help hold space at the planet"
    case distressSavePlanet = "Distress: emergency at the planet"
    case distressBaseOgg = "Distress: attack the starbase with me"
    case distressHelp1 = "Distress: help me, with my ship's state"
    case distressHelp2 = "Distress: help me, with my ship's state (second key)"
    case distressEscorting = "Distress: escorting the friend"
    case distressOgging = "Distress: attacking the enemy"
    case distressBombing = "Distress: bombing the planet"
    case distressControlling = "Distress: holding space at the planet"
    case distressAntiBombing = "Distress: stopping the bomber"
    case distressDontBomb = "Distress: leave the planet for me to bomb"
    case distressDoing1 = "Distress: where I am and what I carry"
    case distressDoing2 = "Distress: where I am and what I carry (second key)"
    case distressFreeBeer = "Distress: the ship is an easy kill"
    case distressNoGas = "Distress: the ship is out of fuel"
    case distressCrippled = "Distress: the ship is badly damaged"
    case distressPickup = "Distress: the ship picked up armies"
    case distressPop = "Distress: armies on the planet"
    case distressOther1 = "Distress: my status"
    case distressOther2 = "Distress: my status (second key)"

    /// The RCD call a distress command sends, or nil for any other command.
    var distressType: DistressType? {
        switch self {
        case .distressHelp: return .generic
        case .distressCarrying: return .carrying
        case .distressTaking: return .take
        case .distressOgg: return .ogg
        case .distressBomb: return .bomb
        case .distressSpaceControl: return .spaceControl
        case .distressSavePlanet: return .savePlanet
        case .distressBaseOgg: return .baseOgg
        case .distressHelp1: return .help1
        case .distressHelp2: return .help2
        case .distressEscorting: return .escorting
        case .distressOgging: return .ogging
        case .distressBombing: return .bombing
        case .distressControlling: return .controlling
        case .distressAntiBombing: return .asw
        case .distressDontBomb: return .asbomb
        case .distressDoing1: return .doing1
        case .distressDoing2: return .doing2
        case .distressFreeBeer: return .freeBeer
        case .distressNoGas: return .noGas
        case .distressCrippled: return .crippled
        case .distressPickup: return .pickup
        case .distressPop: return .pop
        case .distressOther1: return .other1
        case .distressOther2: return .other2
        default: return nil
        }
    }
}

extension Command {
    /// The list a command opens, if it is one of L, P and U.
    var gameList: GameList? {
        switch self {
        case .playerList: return .players
        case .planetList: return .planets
        case .rankList: return .ranks
        default: return nil
        }
    }
}

/// What a distress call is about (SSS-348), picked as COW does: the
/// "target" fields are the planet and ships nearest the pointer, the
/// "nearest" fields those nearest my own ship. Nil is "none", which the
/// call fills with my own slot.
struct DistressTargets: Equatable {
    struct Ship {
        let slot: Int
        let team: Team
        let x: Int
        let y: Int
    }
    struct Place {
        let id: Int
        let x: Int
        let y: Int
    }

    var nearestPlanet = 0
    var targetPlanet = 0
    var nearestEnemy: Int?
    var nearestFriend: Int?
    var nearestPlayer: Int?
    var targetEnemy: Int?
    var targetFriend: Int?
    var targetPlayer: Int?

    /// `ships` are the others in play, never me.
    static func pick(me: Ship, pointer: CGPoint, ships: [Ship], planets: [Place]) -> DistressTargets {
        func distance(_ x: Int, _ y: Int, from point: CGPoint) -> Double {
            let dx = Double(x) - Double(point.x)
            let dy = Double(y) - Double(point.y)
            return dx * dx + dy * dy
        }
        let mine = CGPoint(x: me.x, y: me.y)
        func nearestShip(_ list: [Ship], to point: CGPoint) -> Int? {
            list.min { distance($0.x, $0.y, from: point) < distance($1.x, $1.y, from: point) }?.slot
        }
        func nearestPlace(to point: CGPoint) -> Int {
            planets.min { distance($0.x, $0.y, from: point) < distance($1.x, $1.y, from: point) }?.id ?? 0
        }
        let others = ships.filter { $0.slot != me.slot }
        let enemies = others.filter { $0.team != me.team }
        let friends = others.filter { $0.team == me.team }
        return DistressTargets(
            nearestPlanet: nearestPlace(to: mine), targetPlanet: nearestPlace(to: pointer),
            nearestEnemy: nearestShip(enemies, to: mine), nearestFriend: nearestShip(friends, to: mine),
            nearestPlayer: nearestShip(others, to: mine),
            targetEnemy: nearestShip(enemies, to: pointer), targetFriend: nearestShip(friends, to: pointer),
            targetPlayer: nearestShip(others, to: pointer))
    }
}

extension Notification.Name {
    /// The message field should take the keys (m, SSS-345).
    static let messageFieldRequested = Notification.Name("ParallaxMessageFieldRequested")
    /// Escape left the message field; the object is its window. The map
    /// takes the keys back.
    static let messageFieldDone = Notification.Name("ParallaxMessageFieldDone")
    /// h: open or close Help > Keyboard Controls (SSS-356). The Mac's game
    /// window opens it.
    static let keyboardControlsRequested = Notification.Name("ParallaxKeyboardControlsRequested")
}

/// A key the message view takes before the game sees it (SSS-345): the
/// message key opens the field where no map takes keys (the Messages
/// window), and Escape leaves the field. The rest pass on.
enum MessageFieldKey: Equatable {
    case focusField
    case leaveField
    case pass

    static let escape: UInt16 = 53

    static func action(keyCode: UInt16, characters: String?, typing: Bool, gameTakesKeys: Bool,
                       keymap: [Control: Command]) -> MessageFieldKey {
        if typing { return keyCode == escape ? .leaveField : .pass }
        // Over a map the keymap runs it, so the field opens once.
        guard !gameTakesKeys, let characters, characters.count == 1, let character = characters.first,
              let control = Control.forKey(character), keymap[control] == .message else { return .pass }
        return .focusField
    }
}

/// Who a message goes to (SSS-347). After m, one key picks it, as in COW:
/// A everyone, T your own team, F R K O a team, a slot letter one player.
enum MessageRecipient: Hashable {
    case all
    case team(Team)
    case player(Int)

    /// The four teams a message can go to, in the classic order.
    static let teams: [Team] = [.federation, .roman, .kazari, .orion]

    /// The recipient a key picks, or nil when it names no one: a free
    /// slot, a slot past the last one, or a key with no meaning here.
    static func forKey(_ key: Character, myTeam: Team, slotInGame: (Int) -> Bool) -> MessageRecipient? {
        switch key {
        case "A": return .all
        case "T", "t": return teams.contains(myTeam) ? .team(myTeam) : nil
        case "F": return .team(.federation)
        case "R": return .team(.roman)
        case "K": return .team(.kazari)
        case "O": return .team(.orion)
        default:
            guard let slot = slot(forKey: key), slotInGame(slot) else { return nil }
            return .player(slot)
        }
    }

    /// 0-9 then a-v, the classic slot letters.
    private static func slot(forKey key: Character) -> Int? {
        guard let value = key.asciiValue else { return nil }
        switch key {
        case "0"..."9": return Int(value) - 48
        case "a"..."v": return Int(value) - 97 + 10
        default: return nil
        }
    }

    /// The CP_MESSAGE that sends `message` here.
    func packet(message: String) -> Data {
        switch self {
        case .all: return MakePacket.cpMessage(message: message, team: .independent, individual: 0)
        case .team(let team): return MakePacket.cpMessage(message: message, team: team, individual: 0)
        case .player(let slot): return MakePacket.cpMessage(message: message, team: nil, individual: UInt8(slot))
        }
    }

    /// How the message field names it. `label` gives a slot's "R3 Name".
    func title(myTeam: Team, label: (Int) -> String?) -> String {
        switch self {
        case .all: return "Everyone"
        case .team(let team): return team == myTeam ? "Your team" : "\(team.description) team"
        case .player(let slot): return label(slot) ?? "Player \(NetrekMath.playerLetter(playerId: slot))"
        }
    }

    /// The line to keep for yourself after sending `text`, as COW does: the
    /// server sends a message back only to the team or player it went to,
    /// so one to another team or another player would vanish. Nil when the
    /// server's own copy will come. `label` gives a slot's "R3".
    func copyForMe(text: String, mySlot: Int, myTeam: Team, label: (Int) -> String?) -> String? {
        let to: String
        switch self {
        case .all: return nil
        case .team(let team):
            guard team != myTeam else { return nil }
            to = NetrekMath.teamShortName(team)
        case .player(let slot):
            guard slot != mySlot, let name = label(slot) else { return nil }
            to = name
        }
        let from = label(mySlot) ?? NetrekMath.slotLabel(team: myTeam, slot: mySlot)
        return "\(from)->\(to)".padding(toLength: 9, withPad: " ", startingAt: 0) + text
    }
}

/// The key pressed right after m, while the field waits for an address
/// (SSS-347).
enum MessageAddressKey: Equatable {
    /// Escape: stop writing.
    case leave
    /// Return: keep the recipient already shown and write.
    case keep
    case pick(MessageRecipient)
    /// Says who the keys pick, and keeps waiting.
    case notARecipient

    static let returnKey: UInt16 = 36

    static func action(keyCode: UInt16, characters: String?, myTeam: Team,
                       slotInGame: (Int) -> Bool) -> MessageAddressKey {
        if keyCode == MessageFieldKey.escape { return .leave }
        if keyCode == returnKey { return .keep }
        guard let characters, characters.count == 1, let key = characters.first,
              let recipient = MessageRecipient.forKey(key, myTeam: myTeam, slotInGame: slotInGame) else {
            return .notARecipient
        }
        return .pick(recipient)
    }

    /// The line under the field while it waits.
    static let prompt = "To whom? A everyone, T your team, F R K O a team, or a player's letter. Return keeps it."
}

extension NetrekMath {
    /// "FED", "ROM", "KAZ", "ORI": a team as a message address shows it.
    static func teamShortName(_ team: Team) -> String {
        switch team {
        case .federation: return "FED"
        case .roman: return "ROM"
        case .kazari: return "KAZ"
        case .orion: return "ORI"
        case .independent, .ogg: return "ALL"
        }
    }
}

/// Shift-Q: self destruct, then leave once the ship is gone (SSS-386).
///
/// A classic server never gives a ship back after a self destruct: death.c
/// sets `mustexit` for KQUIT, every team is then refused ("I cannot allow
/// that. Pick another team") and the slot is dropped about 30 s later
/// (daemon.c, `udplayers_poutfit`, GHOSTTIME). So Shift-Q waits for the
/// server to finish with the ship, as COW's q does (`fastQuit`), then leaves.
///
/// Vanilla cancels a self destruct on the next packet the player sends
/// (socket.c), so the countdown flag going away while the ship still flies
/// means "cancelled": stay.
struct SelfDestructLeave {
    /// How long to wait for the server's countdown flag before deciding the
    /// press never took.
    static let grace: TimeInterval = 2

    private(set) var isArmed = false
    private var sawCountdown = false
    private var shipWentDown = false
    private var pressedAt = Date.distantPast

    mutating func pressed(at now: Date) {
        if !isArmed {
            sawCountdown = false
            shipWentDown = false
        }
        isArmed = true
        pressedAt = now
    }

    /// Called with my ship's state at each tick. True once: time to leave.
    mutating func tick(status: SlotStatus, selfDestructing: Bool, at now: Date) -> Bool {
        guard isArmed else { return false }
        switch status {
        case .explode, .dead:
            shipWentDown = true
            return false
        case .alive:
            if shipWentDown {
                // The built-in server can hand a new ship straight back.
                disarm()
                return true
            }
            if selfDestructing {
                sawCountdown = true
            } else if sawCountdown || now.timeIntervalSince(pressedAt) > Self.grace {
                disarm()
            }
            return false
        case .outfit, .free, .observe:
            // The server has counted the death (stats saved), as when COW leaves.
            disarm()
            return true
        }
    }

    mutating func disarm() {
        isArmed = false
        sawCountdown = false
        shipWentDown = false
    }
}

class KeymapController: ObservableObject {

    weak var networkSender: NetworkSending?
    weak var gameStateProvider: (any GameStateProviding)?
    /// Leaves the server after a quit, as Game > Disconnect does.
    var onQuit: (() -> Void)?

    /// Published so the Keyboard Controls window follows Preferences (SSS-312).
    @Published var keymap: [Control:Command] = [:]

    /// Where the player's own keys are saved. The app uses the standard
    /// defaults; each test gets a suite of its own, because the test hosts
    /// run side by side and would otherwise reset each other's keys (SSS-246).
    private let defaults: UserDefaults

    /// What the tactical map shows of the keymap's work: the det circle and
    /// the lock marker (SSS-356). Tests give each their own.
    var marks: TacticalMarks = .shared
    /// The time now; tests set it to check the detonate limit (SSS-355).
    var clock: () -> Date = Date.init
    /// Shift-Q's leave, waiting for the ship to go (SSS-386).
    private var selfDestructLeave = SelfDestructLeave()

    /// Each 20 Hz tick, with my ship as the server reports it.
    func shipTick() {
        let universe = Universe.universe
        guard universe.players.indices.contains(universe.me) else { return }
        let me = universe.players[universe.me]
        shipTick(status: me.slotStatus, selfDestructing: me.selfDestruct)
    }

    func shipTick(status: SlotStatus, selfDestructing: Bool) {
        if selfDestructLeave.tick(status: status, selfDestructing: selfDestructing, at: clock()) {
            onQuit?()
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.setDefaults()
        self.loadSavedKeymaps()
    }
    
    
    func setDefaults() {
        // Built in one go and assigned once, so observers never see an empty map.
        keymap = [
            .zeroKey:.speedZero,
            .oneKey:.speedOne,
            .twoKey:.speedTwo,
            .threeKey:.speedThree,
            .fourKey:.speedFour,
            .fiveKey:.speedFive,
            .sixKey:.speedSix,
            .sevenKey:.speedSeven,
            .eightKey:.speedEight,
            .nineKey:.speedNine,
            .spacebarKey:.nothing,
            .rightParenKey:.speedTen,
            .leftParenKey:.speedTen,
            .semicolon:.lockStarbasePlanet,
            .exclamationMarkKey:.speedEleven,
            .atKey:.speedTwelve,
            .percentKey:.speedMax,
            .poundKey:.speedHalf,
            .lessThanKey:.speedDecrease,
            .greaterThanKey:.speedIncrease,
            .rightBracketKey:.raiseShields,
            .leftBracketKey:.lowerShields,
            .leftCurly:.cloakUp,
            .rightCurly:.cloakDown,
            .underscore:.tractorOn,
            .carrot:.pressorOn,
            .dollar:.tractorPressorOff,
            .aKey:.nothing,
            .bKey:.bombOn,
            .cKey:.cloak,
            .dKey:.detEnemy,
            .eKey:.dockingPermission,
            .fKey:.firePlasma,
            .gKey:.nothing,
            .hKey:.keyboardControls,
            .iKey:.information,
            .jKey:.nothing,
            .kKey:.setCourse,
            .lKey:.lockDestination,
            .mKey:.message,
            .nKey:.nothing,
            .oKey:.orbitOn,
            .pKey:.fireLaser,
            .qKey:.quitGame,
            .rKey:.refit,
            .sKey:.toggleShields,
            .tKey:.fireTorpedo,
            .uKey:.toggleShields,
            .vKey:.nothing,
            .wKey:.nothing,
            .xKey:.beamDown,
            .yKey:.pressorOrBeamsOff,
            .zKey:.beamUp,
            .AKey:.nothing,
            .BKey:.nothing,
            .CKey:.coup,
            .DKey:.detOwn,
            .GKey:.nothing,
            .HKey:.nothing,
            .IKey:.extendedInformation,
            .JKey:.nothing,
            .KKey:.nothing,
            .LKey:.nothing,
            .MKey:.nothing,
            .NKey:.nothing,
            .OKey:.nothing,
            .PKey:.nothing,
            .QKey:.selfDestruct,
            .RKey:.repairOn,
            .SKey:.nothing,
            .TKey:.tractorOrBeamsOff,
            .UKey:.nothing,
            .VKey:.nothing,
            .WKey:.nothing,
            .XKey:.nothing,
            .YKey:.nothing,
            .ZKey:.nothing,
            .leftMouse:.fireTorpedo,
            .otherMouse:.fireLaser,
            .optionLeftMouse:.fireLaser,
            .rightMouse:.setCourse,
            .asteriskKey:.practiceRobot,
            // Distress calls, COW's keys (SSS-348).
            .EKey:.distressHelp,
            .FKey:.distressCarrying,
            .controlTKey:.distressTaking,
            .controlShiftTKey:.distressTaking,
            .controlOKey:.distressOgg,
            .controlBKey:.distressBomb,
            .controlCKey:.distressSpaceControl,
            .controlOneKey:.distressSavePlanet,
            .controlTwoKey:.distressBaseOgg,
            .controlThreeKey:.distressHelp1,
            .controlFourKey:.distressHelp2,
            .controlEKey:.distressEscorting,
            .controlPKey:.distressOgging,
            .controlShiftOKey:.distressOgging,
            .controlMKey:.distressBombing,
            .controlShiftBKey:.distressBombing,
            .controlLKey:.distressControlling,
            .controlShiftCKey:.distressControlling,
            .controlFiveKey:.distressAntiBombing,
            .controlSixKey:.distressDontBomb,
            .controlSevenKey:.distressDoing1,
            .controlEightKey:.distressDoing2,
            .controlFKey:.distressFreeBeer,
            .controlNKey:.distressNoGas,
            .controlHKey:.distressCrippled,
            .controlNineKey:.distressPickup,
            .controlZeroKey:.distressPop,
            .controlAtKey:.distressOther1,
            .controlPoundKey:.distressOther2,
        ]
        // COW's L, P and U open the lists (SSS-350, SSS-351).
        keymap.merge([.LKey: .playerList, .PKey: .planetList, .UKey: .rankList]) { $1 }
    }
    public func setKeymap(control: Control, command: Command) {
        self.keymap[control] = command
        defaults.set(command.rawValue, forKey: control.rawValue)
    }
    func resetKeymaps() {
        for control in Control.allCases {
            defaults.removeObject(forKey: control.rawValue)
        }
        self.setDefaults()
    }
    func loadSavedKeymaps() {
        var loaded = keymap
        defer { keymap = loaded }
        for control in Control.allCases {
            if var commandString = defaults.string(forKey: control.rawValue) {
                // Refit's old name, saved before it worked (SSS-288).
                if commandString == "Refit (unused: use launch ship menu)" { commandString = Command.refit.rawValue }
                // Fast quit's old name (SSS-343).
                if commandString == "Self destruct and quit game" { commandString = Command.quitGame.rawValue }
                // Shift-Q's old name, from when it promised a new ship (SSS-386).
                if commandString == "Self destruct and stay on the server" { commandString = Command.selfDestruct.rawValue }
                for command in Command.allCases {
                    if command.rawValue == commandString {
                        loaded[control] = command
                    }
                }
            }
        }
    }
    //appDelegate.keymapController.setKeymap(control: control, command: command)
    
    func execute(_ control: Control, location: CGPoint?) {
        // A click or a key press: show mouse and keyboard hints (SSS-259).
        GameControllerManager.shared.noteInput(fromController: false)
        if let command = keymap[control] {
            execute(command, location: location)
        }
    }
    func execute(_ command: Command, location: CGPoint?) {
        // Help is no flying, so it opens while paused too.
        if command == .keyboardControls {
            NotificationCenter.default.post(name: .keyboardControlsRequested, object: nil)
            return
        }
        // So are the lists (L, P and U; SSS-350, SSS-351).
        if let list = command.gameList {
            NotificationCenter.default.post(name: .gameListRequested, object: list)
            return
        }
        // Every key, click, tap and stick comes through here, so while the
        // pause menu is open none of them flies the ship.
        guard gameStateProvider?.isPaused != true else { return }
        // Nor while the refit picker is open: steering would break orbit,
        // and its own controls change ship or cancel (SSS-288).
        guard !RefitController.shared.isOpen else { return }
        let universe = Universe.universe
        let players = Universe.universe.players
        let me = Universe.universe.me
        switch command {
            
        case .nothing:
            break
        case .speedZero:
            self.setSpeed(0)
        case .speedOne:
            self.setSpeed(1)
        case .speedTwo:
            self.setSpeed(2)
        case .speedThree:
            self.setSpeed(3)
        case .speedFour:
            self.setSpeed(4)
        case .speedFive:
            self.setSpeed(5)
        case .speedSix:
            self.setSpeed(6)
        case .speedSeven:
            self.setSpeed(7)
        case .speedEight:
            self.setSpeed(8)
        case .speedNine:
            self.setSpeed(9)
        case .speedTen:
            self.setSpeed(10)
        case .speedEleven:
            self.setSpeed(11)
        case .speedTwelve:
            self.setSpeed(12)
        case .speedMax:
            if let myShipType = players[me].ship, let myShipInfo = universe.shipInfo[myShipType] {
                self.setSpeed(myShipInfo.maxSpeed)
            }
        case .speedHalf:
            if let myShipType = players[me].ship, let myShipInfo = universe.shipInfo[myShipType] {
                self.setSpeed(myShipInfo.maxSpeed / 2)
            }
        case .speedIncrease, .speedDecrease:
            let ship = players[me]
            let maxSpeed = ship.ship.flatMap { universe.shipInfo[$0]?.maxSpeed } ?? 12
            let recent = lastSpeedRequest.map { Date().timeIntervalSince($0) < Self.speedPressesRunFor } ?? false
            if let speed = Self.steppedSpeed(current: ship.speed, requested: recent ? ship.throttle : nil,
                                             maxSpeed: maxSpeed, step: command == .speedIncrease ? 1 : -1) {
                self.setSpeed(speed)
            }
            /*
             case speedMax = "Set speed maximum"
             case speedHalf = "Set speed half"
             */
        case .beamUp:
            let cpBeam = MakePacket.cpBeam(state: true)
            networkSender?.send(content: cpBeam)
        case .beamDown:
            let cpBeam = MakePacket.cpBeam(state: false)
            networkSender?.send(content: cpBeam)
        case .bomb:
            let bombState = players[me].bomb
            let cpBomb = MakePacket.cpBomb(state: !bombState )
            networkSender?.send(content: cpBomb)
        case .cloakUp:
            guard gameStateProvider?.gameState == .gameActive else { return }
            let cpCloak = MakePacket.cpCloak(state: true )
            networkSender?.send(content: cpCloak)
            SoundController.soundController.play(sound: .shield, volume: 1.0)
        case .cloakDown:
            guard gameStateProvider?.gameState == .gameActive else { return }
            let cpCloak = MakePacket.cpCloak(state: false )
            networkSender?.send(content: cpCloak)
            SoundController.soundController.play(sound: .shield, volume: 1.0)
            
        case .cloak:
            guard gameStateProvider?.gameState == .gameActive else { return }
            let cloakState = players[me].cloak
            let cpCloak = MakePacket.cpCloak(state: !cloakState )
            networkSender?.send(content: cpCloak)
            SoundController.soundController.play(sound: .shield, volume: 1.0)
            
        case .coup:
            let cpCoup = MakePacket.cpCoup()
            networkSender?.send(content: cpCoup)
            
        case .detEnemy:
            guard gameStateProvider?.gameState == .gameActive else { return }
            // One per server frame, as COW (SSS-355); every press still
            // flashes the det circle (SSS-356).
            let now = clock()
            let send = DetonateLimit.allows(last: marks.lastDetonateSent, now: now)
            marks.noteDetonate(at: now, sent: send)
            guard send else { return }
            let cpDetTorps = MakePacket.cpDetTorps()
            networkSender?.send(content: cpDetTorps)
            SoundController.soundController.play(sound: .detonate, volume: 0.5)
            
        case .detOwn:
            let me = Universe.universe.me
            guard gameStateProvider?.gameState == .gameActive else { return }
            for count in 0..<8 {
                let myTorpNum = UInt8(me * 8 + count)
                let cpDetMyTorps = MakePacket.cpDetMyTorps(torpNum: myTorpNum)
                networkSender?.send(content: cpDetMyTorps)
            }
            SoundController.soundController.play(sound: .detonate, volume: 0.5)
        case .dockingPermission:
            let me = Universe.universe.me
            let cpDockperm = MakePacket.cpDockperm(state: !players[me].dockok)
            networkSender?.send(content: cpDockperm)
        case .information:
            guard let location = location else {
                debugPrint("KeymapController.execute.information location is nil...no information")
                return
            }
            let (closestPlayerOptional,closestPlayerDistance) = findClosestPlayer(location: location)
            let (closestPlanetOptional,closestPlanetDistance) = findClosestPlanet(location: location)
            if closestPlayerDistance < closestPlanetDistance {
                // player is closer
                guard let closestPlayer = closestPlayerOptional else { return }
                closestPlayer.showInfo()
                // Next to the ship on the maps too (SSS-292).
                Task { @MainActor in MapInfo.shared.show(.player(closestPlayer.playerId)) }
            } else {
                // planet is closer
                guard let closestPlanet = closestPlanetOptional else { return }
                DispatchQueue.main.async {
                    closestPlanet.showInfo(team: players[me].team)
                    MapInfo.shared.show(.planet(closestPlanet.planetId))
                }
            }
            
        case .extendedInformation:
            // COW's I: ships only, your own included (SSS-356).
            guard let location else { return }
            guard let player = findClosestPlayer(location: location, includingMe: true).player else { return }
            let id = player.playerId
            Task { @MainActor in MapInfo.shared.toggleExtended(.player(id)) }
        case .keyboardControls:
            break // handled above, before the pause check
        case .playerList, .planetList, .rankList:
            break // handled above, before the pause check
        case .refit:
            // The ship picker, or a line saying why not (SSS-288).
            RefitController.shared.open(keymap: self)
        case .setCourse:
            guard let location = location else {
                debugPrint("KeymapController.execute.setCourse location is nil...holding steady")
                return
            }
            let me = Universe.universe.me
            let netrekDirection = NetrekMath.calculateNetrekDirection(mePositionX: Double(players[me].positionX), mePositionY: Double(players[me].positionY), destinationX: Double(location.x), destinationY: Double(location.y))
            if let cpDirection = MakePacket.cpDirection(netrekDirection: netrekDirection) {
                networkSender?.send(content: cpDirection)
            }
            
        case .toggleShields:
            guard gameStateProvider?.gameState == .gameActive else { return }
            
            let shieldsUp = players[me].shieldsUp
            if shieldsUp {
                let cpShield = MakePacket.cpShield(up: false)
                networkSender?.send(content: cpShield)
            } else {
                let cpShield = MakePacket.cpShield(up: true)
                networkSender?.send(content: cpShield)
            }
            SoundController.soundController.play(sound: .shield, volume: 1.0)
        case .tractorPressorOff:
            let cpTractor = MakePacket.cpTractor(on: false, playerID: 0)
            networkSender?.send(content: cpTractor)
            let cpPressor = MakePacket.cpPressor(on: false, playerID: 0)
            networkSender?.send(content: cpPressor)
            
        case .tractorOn:
            guard let targetLocation = location else {
                debugPrint("KeymapController.execute.tractorBeam location is nil...cannot lock onto nothing")
                return
            }
            let (closestPlayerOptional,_) = findClosestPlayer(location: targetLocation)
            guard let target = closestPlayerOptional else {
                return
            }
            //guard let me = appDelegate.universe.me else { return }
            if target.me == true { return }
            guard target.playerId >= 0 else { return }
            guard target.playerId < 256 else { return }
            let playerID = UInt8(target.playerId)
            let cpTractor = MakePacket.cpTractor(on: true, playerID: playerID)
            networkSender?.send(content: cpTractor)
            
        case .tractorBeam:
            debugPrint("TractorBeam location \(String(describing: location))")
            guard let targetLocation = location else {
                debugPrint("KeymapController.execute.tractorBeam location is nil...cannot lock onto nothing")
                return
            }
            let (closestPlayerOptional,_) = findClosestPlayer(location: targetLocation)
            guard let target = closestPlayerOptional else {
                return
            }
            let me = Universe.universe.me
            if target.me == true { return }
            guard target.playerId >= 0 else { return }
            guard target.playerId < 256 else { return }
            let playerID = UInt8(target.playerId)
            let cpTractor = MakePacket.cpTractor(on: !players[me].tractorFlag, playerID: playerID)
            networkSender?.send(content: cpTractor)
        case .pressorOn:
            debugPrint("PressorBeam location \(String(describing: location))")
            guard let targetLocation = location else {
                debugPrint("KeymapController.execute.pressorBeam location is nil...cannot lock onto nothing")
                return
            }
            let (closestPlayerOptional,_) = findClosestPlayer(location: targetLocation)
            guard let target = closestPlayerOptional else {
                return
            }
            //guard let me = appDelegate.universe.me else { return }
            if target.me == true { return }
            guard target.playerId >= 0 else { return }
            guard target.playerId < 256 else { return }
            let playerID = UInt8(target.playerId)
            let cpPressor = MakePacket.cpPressor(on: true, playerID: playerID)
            networkSender?.send(content: cpPressor)
            
        case .pressorBeam:
            debugPrint("PressorBeam location \(String(describing: location))")
            guard let targetLocation = location else {
                debugPrint("KeymapController.execute.pressorBeam location is nil...cannot lock onto nothing")
                return
            }
            let (closestPlayerOptional,_) = findClosestPlayer(location: targetLocation)
            guard let closestPlayer = closestPlayerOptional else {
                return
            }
            let me = Universe.universe.me
            if closestPlayer.me == true { return }
            guard closestPlayer.playerId >= 0 else { return }
            guard closestPlayer.playerId < 256 else { return }
            let playerID = UInt8(closestPlayer.playerId)
            let cpPressor = MakePacket.cpPressor(on: !players[me].pressor, playerID: playerID)
            networkSender?.send(content: cpPressor)
            
        case .orbit:
            let orbitState = universe.players[me].orbit
            let cpOrbit = MakePacket.cpOrbit(state: !orbitState)
            networkSender?.send(content: cpOrbit)
        case .orbitOn:
            // As COW: a second press on the way in must not break orbit.
            networkSender?.send(content: MakePacket.cpOrbit(state: true))
        case .bombOn:
            guard !players[me].bomb else { return }
            networkSender?.send(content: MakePacket.cpBomb(state: true))
        case .repairOn:
            guard gameStateProvider?.gameState == .gameActive else { return }
            universe.players[me].throttle = 0 // used by slider in tacticalView
            networkSender?.send(content: MakePacket.cpRepair(state: true))
        case .tractorOrBeamsOff, .pressorOrBeamsOff:
            if players[me].tractorFlag || players[me].pressor {
                execute(.tractorPressorOff, location: location)
            } else {
                execute(command == .tractorOrBeamsOff ? .tractorOn : .pressorOn, location: location)
            }
            
        case .lowerShields:
            guard gameStateProvider?.gameState == .gameActive else { return }
            
            let cpShield = MakePacket.cpShield(up: false)
            networkSender?.send(content: cpShield)
            SoundController.soundController.play(sound: .shield, volume: 1.0)
            
        case .raiseShields:
            guard gameStateProvider?.gameState == .gameActive else { return }
            
            let cpShield = MakePacket.cpShield(up: true)
            networkSender?.send(content: cpShield)
            SoundController.soundController.play(sound: .shield, volume: 1.0)
            
        case .repair:
            guard gameStateProvider?.gameState == .gameActive else { return }
            
            let repairState = players[me].repair
            let cpRepair = MakePacket.cpRepair(state: !repairState )
            universe.players[me].throttle = 0 // used by slider in tacticalView
            networkSender?.send(content: cpRepair)
        case .fireLaser:
            guard gameStateProvider?.gameState == .gameActive else { return }
            
            debugPrint("FireLaser location \(String(describing: location))")
            guard let targetLocation = location else {
                debugPrint("KeymapController.execute.fireLaser location is nil...holding fire")
                return
            }
            let me = Universe.universe.me
            let netrekDirection = NetrekMath.calculateNetrekDirection(mePositionX: Double(players[me].positionX), mePositionY: Double(players[me].positionY), destinationX: Double(targetLocation.x), destinationY: Double(targetLocation.y))
            let cpLaser = MakePacket.cpLaser(netrekDirection: netrekDirection)
            networkSender?.send(content: cpLaser)
            
        case .fireTorpedo:
            guard gameStateProvider?.gameState == .gameActive else { return }
            
            debugPrint("LeftMouseDown location \(String(describing: location))")
            guard let targetLocation = location else {
                debugPrint("KeymapController.execute.fireTorpedo location is nil...holding fire")
                return
            }
            let me = Universe.universe.me
            let netrekDirection = NetrekMath.calculateNetrekDirection(mePositionX: Double(players[me].positionX), mePositionY: Double(players[me].positionY), destinationX: Double(targetLocation.x), destinationY: Double(targetLocation.y))
            let cpTorp = MakePacket.cpTorp(netrekDirection: netrekDirection)
            networkSender?.send(content: cpTorp)
        case .firePlasma:
            guard gameStateProvider?.gameState == .gameActive else { return }
            
            debugPrint("firePlasma location \(String(describing: location))")
            guard let targetLocation = location else {
                debugPrint("KeymapController.execute.firePlasma location is nil...holding fire")
                return
            }
            let me = Universe.universe.me
            let netrekDirection = NetrekMath.calculateNetrekDirection(mePositionX: Double(players[me].positionX), mePositionY: Double(players[me].positionY), destinationX: Double(targetLocation.x), destinationY: Double(targetLocation.y))
            let cpPlasma = MakePacket.cpPlasma(netrekDirection: netrekDirection)
            networkSender?.send(content: cpPlasma)
        case .quitGame:
            debugPrint("Quitting game")
            let cpQuit = MakePacket.cpQuit()
            networkSender?.send(content: cpQuit)
            onQuit?()
        case .selfDestruct:
            // The server counts down and the ship blows up; shipTick then
            // leaves, since a classic server gives no new ship after it
            // (SSS-386). Any other packet sent meanwhile cancels it on a
            // vanilla server; on the built-in one a second press does.
            guard gameStateProvider?.gameState == .gameActive else { return }
            networkSender?.send(content: MakePacket.cpQuit())
            selfDestructLeave.pressed(at: clock())
        case .message:
            NotificationCenter.default.post(name: .messageFieldRequested, object: nil)
        case .distressHelp, .distressCarrying, .distressTaking, .distressOgg, .distressBomb,
             .distressSpaceControl, .distressSavePlanet, .distressBaseOgg, .distressHelp1, .distressHelp2,
             .distressEscorting, .distressOgging, .distressBombing, .distressControlling,
             .distressAntiBombing, .distressDontBomb, .distressDoing1, .distressDoing2, .distressFreeBeer,
             .distressNoGas, .distressCrippled, .distressPickup, .distressPop, .distressOther1, .distressOther2:
            guard let type = command.distressType else { return }
            sendDistress(type, pointer: location)
        case .practiceRobot:
            debugPrint("Requesting practice robot")
            let cpPractice = MakePacket.cpPractice()
            networkSender?.send(content: cpPractice)
        case .lockStarbasePlanet:
            guard let lockLocation = location else {
                debugPrint("KeymapController.execute.lockDestination location is nil...awaiting instructions")
                return
            }
            let lockLocationX = Int(lockLocation.x)
            let lockLocationY = Int(lockLocation.y)
            var closestPlanetDistance = 10000
            var closestPlanet: Planet?
            var closestPlayerDistance = 10000
            var closestPlayer: Player?
            
            for planet in Universe.universe.planets {
                let thisPlanetDistance = abs(planet.positionX - lockLocationX) + abs(planet.positionY - lockLocationY)
                if thisPlanetDistance < closestPlanetDistance {
                    closestPlanetDistance = thisPlanetDistance
                    closestPlanet = planet
                }
            }
            for player in Universe.universe.players {
                if player.ship == .starbase && player.me == false {
                    let thisPlayerDistance = abs(player.positionX - lockLocationX) + abs(player.positionY - lockLocationY)
                    if thisPlayerDistance < closestPlayerDistance {
                        closestPlayerDistance = thisPlayerDistance
                        closestPlayer = player
                    }
                }
            }
            if closestPlayerDistance < closestPlanetDistance {
                // lock onto player
                guard let player = closestPlayer else { return }
                guard player.playerId >= 0 && player.playerId < 256 else {
                    debugPrint("keymap.playerlock invalid playerID \(player.playerId)")
                    return
                }
                let cpPlayerLock = MakePacket.cpPlayerLock(playerID: UInt8(player.playerId))
                networkSender?.send(content: cpPlayerLock)
                marks.noteLock(.player(player.playerId))
            } else {
                guard let planet = closestPlanet else { return }
                guard planet.planetId >= 0 && planet.planetId < 256 else {
                    debugPrint("keymap.planetlock invalid planetID \(planet.planetId)")
                    return
                }
                let cpPlanetLock = MakePacket.cpPlanetLock(planetID: UInt8(planet.planetId))
                networkSender?.send(content: cpPlanetLock)
                marks.noteLock(.planet(planet.planetId))
            }
            
        case .lockDestination:
            guard let lockLocation = location else {
                debugPrint("KeymapController.execute.lockDestination location is nil...awaiting instructions")
                return
            }
            let lockLocationX = Int(lockLocation.x)
            let lockLocationY = Int(lockLocation.y)
            var closestPlanetDistance = 10000
            var closestPlanet: Planet?
            var closestPlayerDistance = 10000
            var closestPlayer: Player?
            
            for planet in Universe.universe.planets {
                let thisPlanetDistance = abs(planet.positionX - lockLocationX) + abs(planet.positionY - lockLocationY)
                if thisPlanetDistance < closestPlanetDistance {
                    closestPlanetDistance = thisPlanetDistance
                    closestPlanet = planet
                }
            }
            for player in Universe.universe.players {
                if player.me == false {
                    let thisPlayerDistance = abs(player.positionX - lockLocationX) + abs(player.positionY - lockLocationY)
                    if thisPlayerDistance < closestPlayerDistance {
                        closestPlayerDistance = thisPlayerDistance
                        closestPlayer = player
                    }
                }
            }
            if closestPlayerDistance < closestPlanetDistance {
                // lock onto player
                guard let player = closestPlayer else { return }
                guard player.playerId >= 0 && player.playerId < 256 else {
                    debugPrint("keymap.playerlock invalid playerID \(player.playerId)")
                    return
                }
                let cpPlayerLock = MakePacket.cpPlayerLock(playerID: UInt8(player.playerId))
                networkSender?.send(content: cpPlayerLock)
                marks.noteLock(.player(player.playerId))
            } else {
                guard let planet = closestPlanet else { return }
                guard planet.planetId >= 0 && planet.planetId < 256 else {
                    debugPrint("keymap.planetlock invalid planetID \(planet.planetId)")
                    return
                }
                let cpPlanetLock = MakePacket.cpPlanetLock(planetID: UInt8(planet.planetId))
                networkSender?.send(content: cpPlanetLock)
                marks.noteLock(.planet(planet.planetId))
            }
        }
    }
    /// Whether the server relays binary RCD calls (SSS-348). Tests set it;
    /// the app reads the connection's packet analyzer.
    var serverOffersRCDistress: (() -> Bool)?

    private func offersRCDistress() -> Bool {
        if let serverOffersRCDistress { return serverOffersRCDistress() }
        let sender = networkSender
        return MainActor.assumeIsolated {
            (sender as? ServerConnectionManager)?.analyzer?.serverOffersRCDistress ?? false
        }
    }

    /// Sends an RCD call of `type` to my team about what is under the
    /// pointer, or around my ship when there is no pointer (SSS-348). A
    /// server that offers RC_DISTRESS gets the binary call, which each
    /// client words its own way; any other gets the classic text as a team
    /// message, as COW sends it (senddist.c emergency()).
    func sendDistress(_ type: DistressType, pointer: CGPoint?) {
        guard gameStateProvider?.gameState == .gameActive else { return }
        let universe = Universe.universe
        guard let me = universe.players[safe: universe.me] else { return }
        let team = me.team
        guard MessageRecipient.teams.contains(team) else { return }
        let ships = universe.players
            .filter { $0.playerId != me.playerId && $0.slotStatus == .alive }
            .map { DistressTargets.Ship(slot: $0.playerId, team: $0.team, x: $0.positionX, y: $0.positionY) }
        let planets = universe.planets.map { DistressTargets.Place(id: $0.planetId, x: $0.positionX, y: $0.positionY) }
        let here = DistressTargets.Ship(slot: me.playerId, team: team, x: me.positionX, y: me.positionY)
        let targets = DistressTargets.pick(me: here, pointer: pointer ?? CGPoint(x: me.positionX, y: me.positionY),
                                           ships: ships, planets: planets)
        guard let call = universe.makeDistress(
            type, nearestPlanet: targets.nearestPlanet, nearestEnemy: targets.nearestEnemy,
            nearestFriend: targets.nearestFriend, nearestPlayer: targets.nearestPlayer,
            targetPlanet: targets.targetPlanet, targetEnemy: targets.targetEnemy,
            targetFriend: targets.targetFriend, targetPlayer: targets.targetPlayer) else { return }
        if offersRCDistress() {
            networkSender?.send(content: MakePacket.cpDistress(call, team: team))
        } else if let text = universe.plainText(for: call) {
            networkSender?.send(content: MakePacket.cpMessage(message: text, team: team, individual: 0))
        }
    }

    /// Lock onto a chosen planet or player (SSS-211: a controller's Lock
    /// picks its target by direction, not by the nearest-to-a-point rule).
    func lock(onto target: LockTarget) {
        // What you locked onto, on the maps (SSS-292).
        Task { @MainActor in MapInfo.shared.show(target) }
        switch target {
        case .planet(let id):
            guard id >= 0 && id < 256 else { return }
            networkSender?.send(content: MakePacket.cpPlanetLock(planetID: UInt8(id)))
        case .player(let id):
            guard id >= 0 && id < 256 else { return }
            networkSender?.send(content: MakePacket.cpPlayerLock(playerID: UInt8(id)))
        }
        marks.noteLock(target)
    }

    /// Asks the server for a new ship class: the classic CP_REFIT (SSS-288).
    /// The server decides; `RefitController` reads its answer. Returns
    /// whether the packet went out (not while paused or with no connection).
    @discardableResult
    func refit(to ship: ShipType) -> Bool {
        guard gameStateProvider?.isPaused != true, let networkSender else { return false }
        networkSender.send(content: MakePacket.cpRefit(newShip: ship))
        return true
    }

    /// Tractor or pressor a chosen ship (SSS-21: a controller's quick menu
    /// picks the ship by aim and range, not the nearest-to-a-point rule).
    func beam(pressor: Bool, at playerID: Int) {
        guard gameStateProvider?.isPaused != true else { return }
        guard playerID >= 0 && playerID < 256, playerID != Universe.universe.me else { return }
        let id = UInt8(playerID)
        networkSender?.send(content: pressor ? MakePacket.cpPressor(on: true, playerID: id)
                                             : MakePacket.cpTractor(on: true, playerID: id))
    }

    private func findClosestPlanet(location: CGPoint) -> (planet: Planet?,distance: Int) {
        var closestPlanetDistance = 10000
        var closestPlanet: Planet?
        for planet in Universe.universe.planets {
            let thisPlanetDistance = abs(planet.positionX - Int(location.x)) + abs(planet.positionY - Int(location.y))
            if thisPlanetDistance < closestPlanetDistance {
                closestPlanetDistance = thisPlanetDistance
                closestPlanet = planet
            }
        }
        return (closestPlanet,closestPlanetDistance)
    }
    private func findClosestPlayer(location: CGPoint, includingMe: Bool = false) -> (player: Player?, distance: Int) {
        var closestPlayerDistance = 10000
        var closestPlayer: Player?
        for player in Universe.universe.players {
            if includingMe ? MapInfoCard.shipIsInPlay(status: player.slotStatus, x: player.positionX, y: player.positionY)
                           : player.me == false {
                let thisPlayerDistance = abs(player.positionX - Int(location.x)) + abs(player.positionY - Int(location.y))
                if thisPlayerDistance < closestPlayerDistance {
                    closestPlayerDistance = thisPlayerDistance
                    closestPlayer = player
                }
            }
        }
        return (closestPlayer, closestPlayerDistance)
    }
    /// Faster and Slower presses this close together step from the speed
    /// last asked for; after a pause, from the ship's real speed, which the
    /// server may have changed (orbit, repair, docking, death).
    static let speedPressesRunFor: TimeInterval = 2
    private var lastSpeedRequest: Date?

    /// The speed one Faster or Slower press asks for, or nil when it would
    /// change nothing. Like classic clients, a quick run of presses steps from
    /// the speed last asked for, so three presses while the ship is still
    /// speeding up add three, not one.
    static func steppedSpeed(current: Int, requested: Int?, maxSpeed: Int, step: Int) -> Int? {
        let from = min(requested ?? current, maxSpeed)
        let speed = min(max(from + step, 0), maxSpeed)
        return speed == from && speed == current ? nil : speed
    }

    func setSpeed(_ speed: Int) {
        if let cpSpeed = MakePacket.cpSpeed(speed: speed) {
            networkSender?.send(content: cpSpeed)
            // Recorded for anything that wants the speed last asked for
            // (the tactical view slider reads it).
            let universe = Universe.universe
            universe.players[universe.me].throttle = speed
            lastSpeedRequest = Date()
        }
    }
    
}
