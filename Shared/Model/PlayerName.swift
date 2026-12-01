//
//  PlayerName.swift
//  Parallax
//
//  The player's Netrek name (SSS-286): the rules a name must pass, the
//  password Parallax makes for it, and which login to send, or whether to
//  ask for a name first. All pure, so tests need no Keychain or iCloud.
//
//  On a classic server a name is a character: the first login with a new
//  name and a password creates it, and later logins need that password.
//  Each server keeps its own characters, so a name can be taken on one
//  server and free on the next. Nothing new goes on the wire; this is the
//  normal CP_LOGIN flow.
//

import Foundation
import NetrekProtocol

// MARK: - Name rules

enum PlayerNameRule {
    /// SP_PL_LOGIN and CP_LOGIN keep 16 bytes for the name, NUL included.
    static let maxLength = 15

    /// The one message for every refused name, so it never hints at which
    /// word was matched.
    static let differentName = "Please choose a different name."
    static let tooLong = "Names can be at most \(maxLength) letters long."
    static let empty = "Please type a name."

    /// Simple punctuation classic players use in names, like "[DH]Spock" or "Mr.X".
    private static let punctuation = Set(".-_'!?()[]*+=~^@#&:,")

    /// The name as it will be sent: spaces at either end removed.
    static func cleaned(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Nil when the name can be used, or the message to show.
    static func problem(with name: String) -> String? {
        let name = cleaned(name)
        if name.isEmpty { return empty }
        // Letters, digits, spaces and simple punctuation, all plain ASCII,
        // so every classic client can show it.
        guard name.unicodeScalars.allSatisfy(isAllowed) else { return differentName }
        if name.utf8.count > maxLength { return tooLong }
        if isReserved(name) || NameBlocklist.matches(name) { return differentName }
        return nil
    }

    static func isUsable(_ name: String) -> Bool {
        problem(with: name) == nil
    }

    private static func isAllowed(_ scalar: Unicode.Scalar) -> Bool {
        guard scalar.isASCII else { return false }
        let character = Character(scalar)
        return character.isLetter || character.isNumber || character == " " || punctuation.contains(character)
    }

    /// Guest names (anyone can use them, see `ChatPlayer.isGuest`), "Robot"
    /// and the robots' logins (`RobotRule`). Checked loosely too, so
    /// "Guest 2" and "R0BOT" are refused.
    private static func isReserved(_ name: String) -> Bool {
        let letters = name.lowercased().filter { $0.isLetter || $0.isNumber }
        if ChatPlayer.isGuestName(name) || ChatPlayer.isGuestName(letters) { return true }
        if RobotRule.isRobot(login: name) || RobotRule.isRobot(login: letters) { return true }
        return NameBlocklist.folded(name) == NameBlocklist.folded("robot")
    }
}

// MARK: - Password

enum NetrekPassword {
    /// CP_LOGIN keeps 16 bytes for the password, NUL included
    /// (`MakePacket.make16Tuple` cuts anything longer).
    static let length = 15

    /// Printable ASCII without the space, quotes, backslash and backtick,
    /// and without look-alikes (0 O o, 1 I l), so a player who reads it off
    /// Settings can type it into another client.
    static let alphabet: [Character] = (33...126)
        .map { Character(Unicode.Scalar(UInt8($0))) }
        .filter { !"\"'`\\0Oo1Il".contains($0) }

    static func generate() -> String {
        var generator = SystemRandomNumberGenerator()
        return generate(using: &generator)
    }

    static func generate<G: RandomNumberGenerator>(using generator: inout G) -> String {
        String((0..<length).map { _ in alphabet[Int.random(in: 0..<alphabet.count, using: &generator)] })
    }

    /// Nil when a password typed by a veteran can be sent, or the message.
    static func problem(with password: String) -> String? {
        if password.isEmpty { return "Please type the password." }
        guard password.unicodeScalars.allSatisfy({ $0.isASCII && $0.value >= 32 && $0.value < 127 }) else {
            return "Netrek passwords use plain letters, digits and punctuation."
        }
        if password.utf8.count > length { return "Netrek passwords can be at most \(length) characters long." }
        return nil
    }
}

// MARK: - The name screen

enum NameScreenRule {
    static let needsItsPassword = "Please type its password, or pick another name."

    /// Nil when the name screen's answer can be saved, or the message.
    /// `hasPasswordHere`: this device already keeps a password for the name.
    static func problem(name: String, typedPassword: String, reason: NamePromptReason,
                        hasPasswordHere: Bool) -> String? {
        let name = PlayerNameRule.cleaned(name)
        if let message = PlayerNameRule.problem(with: name) { return message }
        if !typedPassword.isEmpty, let message = NetrekPassword.problem(with: typedPassword) { return message }
        guard typedPassword.isEmpty else { return nil }
        // The name the screen opened with is a character already: it needs
        // its password. A server that refused it refused this device's.
        switch reason {
        case .needsPassword(let known) where known == name && !hasPasswordHere:
            return needsItsPassword
        case .nameTaken(let known) where known == name:
            return needsItsPassword
        default:
            return nil
        }
    }
}

// MARK: - Which login

/// What goes in CP_LOGIN.
enum OnlineLogin: Equatable {
    case named(name: String, password: String)
    case guest

    var isGuest: Bool { self == .guest }

    /// What the connecting screen says.
    static func loggingIn(_ login: OnlineLogin?) -> String {
        switch login {
        case .named(let name, _): return "Logging in as \(name)"
        case .guest: return "Logging in as guest"
        case nil: return "Logging in"
        }
    }
}

/// Why the name screen opens.
enum NamePromptReason: Equatable {
    /// The first Play Online on this device, with no name yet.
    case firstTime
    /// A name came from another device through iCloud but its password
    /// didn't (Apple TV never gets iCloud Keychain items).
    case needsPassword(name: String)
    /// The server refused the name and password: someone else has it there.
    case nameTaken(name: String)
    /// Opened by the player, from Settings or team select.
    case chosen
}

/// How the player left the name screen.
enum NamePromptOutcome: Equatable {
    /// Chose this name (already saved).
    case named(String)
    case guest
    /// Closed it without choosing: nothing changes and no game starts.
    case cancelled
}

/// One showing of the name screen.
struct NamePrompt: Identifiable, Equatable {
    let id = UUID()
    let reason: NamePromptReason
    /// The server to join once the player has answered, or nil when the
    /// screen was opened from Settings or the server list.
    let host: String?
    /// Opened from team select, already logged in: a new name needs a new login.
    var rejoins = false
}

/// What happens after the name screen closes.
enum NamePromptFollowUp: Equatable {
    case connect(host: String)
    case rejoin(host: String)
    case nothing

    static func after(_ prompt: NamePrompt, _ outcome: NamePromptOutcome) -> NamePromptFollowUp {
        guard let host = prompt.host else { return .nothing }
        switch outcome {
        case .cancelled:
            return .nothing
        case .guest:
            // Already in as guest from team select: stay.
            return prompt.rejoins ? .nothing : .connect(host: host)
        case .named:
            return prompt.rejoins ? .rejoin(host: host) : .connect(host: host)
        }
    }
}

enum OnlineLoginPlan: Equatable {
    case login(OnlineLogin)
    case ask(NamePromptReason)
}

/// What this device knows, as plain values.
struct PlayerNameFacts: Equatable {
    /// The synced name, or empty for none.
    var name: String
    /// That name's password on this device, if the Keychain has one.
    var password: String?
    /// The first-time question was answered here, either way.
    var askedForName: Bool
    /// The "enter its password" question was answered here for this name.
    var askedForPassword: Bool
    /// This server refused the name before.
    var takenOnThisServer: Bool
}

enum OnlineLoginPlanner {
    /// Ask once, never block: each question shows at most once on a
    /// device, and every other way ends in a login.
    static func plan(_ facts: PlayerNameFacts) -> OnlineLoginPlan {
        guard !facts.name.isEmpty else {
            return facts.askedForName ? .login(.guest) : .ask(.firstTime)
        }
        guard let password = facts.password, !password.isEmpty else {
            return facts.askedForPassword ? .login(.guest) : .ask(.needsPassword(name: facts.name))
        }
        // Told once that the name is taken here; guest from then on.
        if facts.takenOnThisServer { return .login(.guest) }
        return .login(.named(name: facts.name, password: password))
    }

    /// The login for the built-in server (missions and Skirmish): the
    /// player's name with no password, so the game's messages say the name
    /// rather than "guestN". It keeps no users, so nothing is saved and no
    /// password goes into the engine. Guest when there is no usable name
    /// (SSS-307).
    static func localLogin(name: String) -> OnlineLogin {
        let name = PlayerNameRule.cleaned(name)
        guard PlayerNameRule.isUsable(name) else { return .guest }
        return .named(name: name, password: "")
    }

    /// True when a server answered a named login with SP_LOGIN refused:
    /// PacketAnalyzer then moves straight from slot found to no server.
    static func isNameRefused(from oldState: GameState, to newState: GameState, sent: OnlineLogin?) -> Bool {
        guard case .named = sent else { return false }
        return oldState == .serverSlotFound && newState == .noServerSelected
    }
}

// MARK: - Names taken on a server

/// The servers that refused each name, so a taken name is only reported
/// once per server and then that server gets a guest login.
struct TakenNames: Codable, Equatable {
    private var hosts: [String: Set<String>] = [:]

    func isTaken(_ name: String, on host: String) -> Bool {
        hosts[name]?.contains(host.lowercased()) ?? false
    }

    mutating func markTaken(_ name: String, on host: String) {
        hosts[name, default: []].insert(host.lowercased())
    }

    /// The player typed the password, or picked the name again on purpose.
    mutating func clear(_ name: String, on host: String) {
        hosts[name]?.remove(host.lowercased())
        if hosts[name]?.isEmpty == true { hosts[name] = nil }
    }
}

// MARK: - The synced name

/// The name kept in iCloud's key-value store, with the time it was chosen
/// so the newest choice wins across devices. An empty name is a choice too:
/// Play as Guest on one device plays as guest on all of them.
struct PlayerIdentity: Codable, Equatable {
    var name: String
    var changed: Date

    static let none = PlayerIdentity(name: "", changed: .distantPast)

    /// The newest wins; on a tie `other` (iCloud's copy) wins, so every
    /// device ends up with the same one.
    func merged(with other: PlayerIdentity?) -> PlayerIdentity {
        guard let other else { return self }
        return other.changed >= changed ? other : self
    }
}

// MARK: - Login field

enum NetrekUserInfo {
    /// Classic clients send the computer's user name in the login field,
    /// and servers show it beside the name. Parallax always sends its own
    /// name instead, so nothing about the player goes out. The server
    /// checks only the name and password.
    static let neutral = "parallax"
}
