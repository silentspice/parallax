//
//  ChatSafety.swift
//  Parallax
//
//  Chat safety on public servers (SSS-285, App Review guideline 1.2): mute
//  a player, hide all chat from other players, and report a player by
//  email. All of it happens on this device, like the ignore command in
//  classic clients: nothing new is sent to the server, so the classic
//  protocol is unchanged. Server and game messages (kills, planets taken,
//  server notices) always show.
//

import Combine
import Foundation
import NetrekProtocol
import SwiftUI

/// Reads who sent a message from its classic header: "F3->ALL", "R0->FED",
/// "Kc->K4". The slot is the player letter (0-9, then a-v); servers written
/// in Swift (netrek-server, the embedded one) write it in decimal, "F12->".
/// Server messages ("GOD->ALL", "Earth->FED", "Kli->ALL"), warnings and the
/// client's own lines have no such header, so they have no sender.
enum ChatSender {
    private static let teamLetters: Set<Character> = ["F", "R", "K", "O", "I"]

    static func slot(in message: String) -> Int? {
        let text = message.drop { $0 == " " }
        guard let arrow = text.range(of: "->") else { return nil }
        let header = text[text.startIndex..<arrow.lowerBound]
        guard let team = header.first, teamLetters.contains(team) else { return nil }
        let id = header.dropFirst()
        if id.count == 1, let letter = id.first {
            return slot(letter: letter)
        }
        if id.count == 2, id.allSatisfy(\.isASCIIDigit), let slot = Int(id), slot < 32 {
            return slot
        }
        return nil
    }

    private static func slot(letter: Character) -> Int? {
        guard let value = letter.asciiValue else { return nil }
        switch letter {
        case "0"..."9": return Int(value) - 48
        case "a"..."v": return Int(value) - 97 + 10
        default: return nil
        }
    }
}

private extension Character {
    var isASCIIDigit: Bool { ("0"..."9").contains(self) }
}

/// Which of the message lists a message is in (SSS-353), as COW splits
/// its message windows. Read from the address every server writes at the
/// start of a message and from the kill wording, so it works on classic
/// servers and on the built-in one, which sends no message flags.
enum MessageStream: String, CaseIterable, Identifiable {
    /// Every message, in the order it came: COW's review window.
    case everything
    case all
    case team
    /// To you alone, and what you sent to one player.
    case toYou
    /// Kills, and planets reporting they are being bombed.
    case kills

    var id: String { rawValue }

    var title: String {
        switch self {
        case .everything: return "Everything"
        case .all: return "All"
        case .team: return "Team"
        case .toYou: return "To You"
        case .kills: return "Kills"
        }
    }

    /// The team names a message can be addressed to, before and after the
    /// app's own names (KLI shows as KAZ).
    private static let teamNames: Set<Substring> = ["FED", "ROM", "KLI", "KAZ", "ORI", "IND"]

    /// The stream `text` belongs in; never `.everything`.
    static func of(_ text: String) -> MessageStream {
        // A player's words are chat, even when they talk about kills.
        if ChatSender.slot(in: text) == nil,
           text.contains("was kill") || text.contains("killed by") || text.contains("We are being attacked") {
            return .kills
        }
        guard let address = destination(in: text) else { return .all }
        if address == "ALL" { return .all }
        if teamNames.contains(address) { return .team }
        return .toYou
    }

    /// What follows the arrow in a "R3->FED" address: "ALL", a team, or a
    /// player such as "F1". Nil for a line with no address.
    private static func destination(in text: String) -> Substring? {
        let line = text.drop { $0 == " " }
        guard let arrow = line.range(of: "->"),
              line.distance(from: line.startIndex, to: arrow.lowerBound) <= 8 else { return nil }
        let from = line[line.startIndex..<arrow.lowerBound]
        guard !from.isEmpty, !from.contains(" ") else { return nil }
        let to = line[arrow.upperBound...].prefix { $0 != " " && $0 != ":" }
        return to.isEmpty ? nil : to
    }
}

/// A player as the server's SP_PL_LOGIN reports them, kept with each of
/// their messages: a slot can change hands, so this isn't looked up later.
struct ChatPlayer: Equatable {
    let slot: Int
    let name: String
    let login: String
    /// The host the server reports ("" when it sends none).
    let host: String
    /// Team and slot letter, as in "F3".
    let label: String

    /// A guest, or a player with no name: anyone can use that name, so a
    /// mute only lasts for this game. NetrekServerLib numbers its guests
    /// (guest1, guest2), so those count too.
    var isGuest: Bool {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty || Self.isGuestName(trimmed) || Self.isGuestName(login)
    }

    /// Also used to refuse guest names as a player's own name (SSS-286).
    static func isGuestName(_ text: String) -> Bool {
        let lowered = text.lowercased()
        guard lowered.hasPrefix("guest") else { return false }
        return lowered.dropFirst("guest".count).allSatisfy(\.isASCIIDigit)
    }

    init(slot: Int, name: String, login: String, host: String, label: String) {
        self.slot = slot
        self.name = name
        self.login = login
        self.host = host
        self.label = label
    }

    init(_ player: Player) {
        self.init(slot: player.playerId,
                  name: player.name,
                  login: player.login,
                  host: player.monitor,
                  label: NetrekMath.slotLabel(team: player.team, slot: player.playerId))
    }

    /// How a report and the player list name them.
    var title: String {
        isGuest ? "Guest (\(label))" : "\(name) (\(label))"
    }
}

/// One incoming message, with its sender as they were when it arrived.
struct ChatMessage: Identifiable, Equatable {
    enum Sender: Equatable {
        /// The server, the game or the client itself.
        case server
        /// Your own message, echoed back by the server.
        case me
        case player(ChatPlayer)
    }

    let id: Int
    let text: String
    let sender: Sender
    let server: String
    let receivedAt: Date
    /// Where it is listed (SSS-353).
    var stream: MessageStream = .all
    /// Its place in the universe's message list, nil for the app's own
    /// copy of a message you sent.
    var universeIndex: Int?

    /// The other player who wrote it, or nil.
    var player: ChatPlayer? {
        if case let .player(player) = sender { return player }
        return nil
    }

    /// The name of the other player who wrote it, or nil.
    var playerName: String? { player?.name }
}

/// A saved mute of a named player. Names are only unique on one server,
/// and a stranger can pick the same name, so the server and login are part
/// of the key. Mutes saved before logins were kept have none and match any
/// login.
struct MutedPlayer: Codable, Hashable {
    let name: String
    let server: String
    var login: String?

    init(name: String, server: String, login: String? = nil) {
        self.name = name
        self.server = server
        self.login = login
    }

    func matches(_ player: ChatPlayer, on server: String) -> Bool {
        !player.isGuest && name == player.name && self.server == server
            && (login == nil || login == player.login)
    }
}

/// A guest muted for this game only: by slot, and by host when the server
/// sends one. Never saved or synced.
struct GuestMute: Hashable {
    let slot: Int
    let host: String
    let server: String
    let label: String

    /// How the Muted Players list shows it.
    var title: String { "Guest (\(label), this game)" }

    func matches(_ player: ChatPlayer, on server: String) -> Bool {
        player.isGuest && player.slot == slot && self.server == server && (host.isEmpty || host == player.host)
    }
}

/// Whether a message shows, given the switch and the mutes.
enum ChatFilter {
    static func isShown(
        _ message: ChatMessage,
        showsPlayerChat: Bool,
        muted: Set<MutedPlayer>,
        guestMutes: [GuestMute] = []
    ) -> Bool {
        guard let player = message.player else { return true }
        // Single-player games have only you and the bots.
        guard message.server != ChatSafety.localServer else { return true }
        guard showsPlayerChat else { return false }
        return !isMuted(player, on: message.server, muted: muted, guestMutes: guestMutes)
    }

    static func isMuted(_ player: ChatPlayer, on server: String, muted: Set<MutedPlayer>, guestMutes: [GuestMute]) -> Bool {
        if player.isGuest {
            return guestMutes.contains { $0.matches(player, on: server) }
        }
        return muted.contains { $0.matches(player, on: server) }
    }
}

/// The email a report opens, to the studio's address from its build config
/// (SSS-392). Apple TV has no mail, so it shows the same details for the
/// player to send another way. With no address (an open-source build) there
/// is nowhere to send a report, and no Report button shows.
struct ChatReport: Equatable {
    /// True when this build has a report address.
    static var isAvailable: Bool { !StudioConfig.current.chatReportAddress.isEmpty }

    let playerName: String
    var login = ""
    /// Only when the server sent one. It can be the player's IP address.
    var host = ""
    /// Team and slot letter, as in "F3".
    var label = ""
    let server: String
    let time: Date
    let messages: [String]
    var address = StudioConfig.current.chatReportAddress

    var timeText: String {
        time.formatted(date: .abbreviated, time: .complete)
    }

    var subject: String {
        "Parallax chat report: \(playerName) on \(server)"
    }

    /// The player, login, host, server, time and what they said, one item a line.
    var details: String {
        var lines = [label.isEmpty ? "Player: \(playerName)" : "Player: \(playerName) (\(label))"]
        if !login.isEmpty { lines.append("Login: \(login)") }
        if !host.isEmpty { lines.append("Host: \(host)") }
        lines += [
            "Server: \(server)",
            "Time: \(timeText)",
        ]
        if !messages.isEmpty {
            lines.append(messages.count == 1 ? "Message:" : "Messages:")
            lines += messages.map { $0.trimmingCharacters(in: .newlines) }
        }
        return lines.joined(separator: "\n")
    }

    var body: String {
        ["I want to report a player in Parallax.", "", details, "", "Anything else you want us to know:", ""]
            .joined(separator: "\n")
    }

    var mailtoURL: URL? {
        guard !address.isEmpty else { return nil }
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = address
        components.queryItems = [
            URLQueryItem(name: "subject", value: subject),
            URLQueryItem(name: "body", value: body),
        ]
        return components.url
    }

    /// The one way every Report button sends a report: try the mail link,
    /// and when nothing takes it (no mail app, no account, Apple TV) call
    /// `fallback` so the details screen shows. `open` is the platform's
    /// open-URL call, which reports whether the link was accepted.
    func send(open: (URL, @escaping (Bool) -> Void) -> Void, fallback: @escaping (ChatReport) -> Void) {
        guard let url = mailtoURL else {
            fallback(self)
            return
        }
        open(url) { accepted in
            if !accepted { fallback(self) }
        }
    }
}

/// Keeps the messages with their senders, the mute list and the switch
/// (stored, and synced with iCloud, by ChatSettingsStore). Every screen that shows messages reads `visibleMessages` or
/// `lastVisibleText` instead of the universe's raw messages.
@MainActor
final class ChatSafety: ObservableObject {
    static let shared = ChatSafety(cloud: NSUbiquitousKeyValueStore.default)

    /// ServerConnectionManager's name for the embedded single-player server.
    static let localServer = "local"
    /// Scroll-back in the Messages window (SSS-353).
    private static let logLimit = 1_000

    @Published private(set) var log: [ChatMessage] = []
    @Published private(set) var muted: Set<MutedPlayer>
    /// Guests muted in this game. Kept in memory only, and cleared when
    /// you leave the server.
    @Published private(set) var guestMutes: [GuestMute] = []
    /// "Show Chat from Other Players" in Settings. On unless turned off.
    @Published var showsPlayerChat: Bool {
        didSet {
            if showsPlayerChat != settings.state.showsPlayerChat {
                settings.setShowsPlayerChat(showsPlayerChat)
            }
        }
    }
    /// "Sync Chat Settings with iCloud" in Settings. On unless turned off.
    @Published var syncsWithICloud: Bool {
        didSet { settings.syncsWithICloud = syncsWithICloud }
    }

    let settings: ChatSettingsStore

    /// Every saved mute on every server, for Settings.
    var mutedList: [MutedPlayer] {
        muted.sorted {
            ($0.name.lowercased(), $0.server, $0.login ?? "") < ($1.name.lowercased(), $1.server, $1.login ?? "")
        }
    }

    /// Saved mutes and this game's guests.
    var mutedCount: Int { muted.count + guestMutes.count }

    /// The server now connected; each app sets it from ServerConnectionManager.
    var serverName: () -> String? = { nil }

    var currentServer: String { serverName() ?? "unknown server" }

    private weak var universe: Universe?
    private var seenCount = 0
    /// Text to show instead of messages not yet read, by their index.
    private var rewordings: [Int: String] = [:]
    private var nextID = 0
    private var cancellables = Set<AnyCancellable>()

    /// With no `cloud` the settings stay on this device (tests use that).
    init(universe: Universe? = .universe, defaults: UserDefaults = .standard, cloud: KeyValueSyncStore? = nil) {
        self.universe = universe
        settings = ChatSettingsStore(defaults: defaults, cloud: cloud)
        muted = settings.state.mutedPlayers
        showsPlayerChat = settings.state.showsPlayerChat
        syncsWithICloud = settings.syncsWithICloud
        settings.onChange = { [weak self] in self?.applySettings() }

        universe?.$messages
            .receive(on: DispatchQueue.main)
            .sink { [weak self] messages in
                self?.sync(with: messages)
            }
            .store(in: &cancellables)
    }

    // MARK: - Incoming messages

    /// Catches up with the universe's message list. It only grows, until
    /// leaving a server empties it.
    func sync(with messages: [String]) {
        if messages.count < seenCount {
            // Left the server: its log and its guests go with it.
            log = []
            guestMutes = []
            rewordings = [:]
            seenCount = 0
        }
        guard messages.count > seenCount else { return }
        for index in seenCount..<messages.count {
            receive(rewordings.removeValue(forKey: index) ?? messages[index],
                    sender: { [weak universe] slot in universe?.players[safe: slot].map(ChatPlayer.init) },
                    mySlot: universe?.me ?? -1,
                    universeIndex: index)
        }
        seenCount = messages.count
    }

    /// The app's own copy of a message you sent to another team or one
    /// player, which the server does not send back (SSS-347).
    func noteSent(_ text: String, at time: Date = Date()) {
        append(ChatMessage(id: nextID, text: text, sender: .me, server: currentServer, receivedAt: time,
                           stream: MessageStream.of(text)))
    }

    /// Shows `text` in place of the universe's message at `index` (SSS-349:
    /// a distress call in the app's own words).
    func reword(messageAt index: Int, as text: String) {
        guard index >= seenCount else {
            if let row = log.firstIndex(where: { $0.universeIndex == index }) {
                let old = log[row]
                log[row] = ChatMessage(id: old.id, text: text, sender: old.sender, server: old.server,
                                       receivedAt: old.receivedAt, stream: MessageStream.of(text),
                                       universeIndex: index)
            }
            return
        }
        rewordings[index] = text
    }

    func receive(_ text: String, sender lookUp: (Int) -> ChatPlayer?, mySlot: Int, at time: Date = Date(),
                 universeIndex: Int? = nil) {
        let sender: ChatMessage.Sender
        if let slot = ChatSender.slot(in: text) {
            if slot == mySlot {
                sender = .me
            } else if let player = lookUp(slot) {
                sender = .player(player)
            } else {
                // Not known yet: no name, so it counts as a guest.
                let label = NetrekMath.playerLetter(playerId: slot)
                let unknown = ChatPlayer(slot: slot, name: "", login: "", host: "", label: label)
                sender = .player(unknown)
            }
        } else {
            sender = .server
        }
        append(ChatMessage(id: nextID, text: text, sender: sender, server: currentServer, receivedAt: time,
                           stream: MessageStream.of(text), universeIndex: universeIndex))
    }

    private func append(_ message: ChatMessage) {
        log.append(message)
        nextID += 1
        if log.count > Self.logLimit {
            log.removeFirst(log.count - Self.logLimit)
        }
    }

    // MARK: - What shows

    var visibleMessages: [ChatMessage] {
        log.filter(isShown)
    }

    private func isShown(_ message: ChatMessage) -> Bool {
        ChatFilter.isShown(message, showsPlayerChat: showsPlayerChat, muted: muted, guestMutes: guestMutes)
    }

    /// One stream's messages that show, oldest first (SSS-353).
    func visibleMessages(in stream: MessageStream) -> [ChatMessage] {
        stream == .everything ? visibleMessages : log.filter { $0.stream == stream && isShown($0) }
    }

    func visibleMessages(last count: Int) -> ArraySlice<ChatMessage> {
        visibleMessages.suffix(count)
    }

    /// The newest message that shows, for the one-line message on the map.
    var lastVisibleText: String {
        lastVisibleMessage?.text ?? ""
    }

    /// The newest message that shows, with when it arrived, so the game's
    /// message line can fade it (SSS-366).
    var lastVisibleMessage: ChatMessage? {
        log.last(where: isShown)
    }

    /// Messages from one player on this server, oldest first: a named
    /// player by name and login, a guest by slot and host.
    func messages(from player: ChatPlayer) -> [ChatMessage] {
        let server = currentServer
        return log.filter { message in
            guard message.server == server, let sender = message.player else { return false }
            if player.isGuest {
                return sender.isGuest && sender.slot == player.slot && sender.host == player.host
            }
            return sender.name == player.name && sender.login == player.login
        }
    }

    // MARK: - Muting

    func isMuted(_ player: ChatPlayer) -> Bool {
        ChatFilter.isMuted(player, on: currentServer, muted: muted, guestMutes: guestMutes)
    }

    /// A named player is saved (and synced) by name, login and server; a
    /// guest is muted by slot for this game only.
    func mute(_ player: ChatPlayer) {
        let server = currentServer
        if player.isGuest {
            guard !guestMutes.contains(where: { $0.matches(player, on: server) }) else { return }
            guestMutes.append(GuestMute(slot: player.slot, host: player.host, server: server, label: player.label))
        } else {
            settings.setMuted(MutedPlayer(name: player.name, server: server, login: player.login), true)
        }
    }

    /// Clears every mute that hides this player, older ones with no login too.
    func unmute(_ player: ChatPlayer) {
        let server = currentServer
        if player.isGuest {
            guestMutes.removeAll { $0.matches(player, on: server) }
        } else {
            for entry in muted where entry.matches(player, on: server) {
                settings.setMuted(entry, false)
            }
        }
    }

    /// From Settings, where any server's mutes are listed.
    func unmute(_ player: MutedPlayer) {
        settings.setMuted(player, false)
    }

    func unmute(guest: GuestMute) {
        guestMutes.removeAll { $0 == guest }
    }

    /// After a change here or from another device.
    private func applySettings() {
        let state = settings.state
        if muted != state.mutedPlayers { muted = state.mutedPlayers }
        if showsPlayerChat != state.showsPlayerChat { showsPlayerChat = state.showsPlayerChat }
    }

    // MARK: - Reporting

    /// A report on a player, with their last few messages on this server.
    func report(_ player: ChatPlayer) -> ChatReport {
        ChatReport(playerName: player.isGuest ? "Guest" : player.name,
                   login: player.login,
                   host: player.host,
                   label: player.label,
                   server: currentServer,
                   time: Date(),
                   messages: messages(from: player).suffix(5).map(\.text))
    }

    /// A report on one message; nil for a server message or your own.
    func report(message: ChatMessage) -> ChatReport? {
        guard let player = message.player else { return nil }
        return ChatReport(playerName: player.isGuest ? "Guest" : player.name,
                          login: player.login,
                          host: player.host,
                          label: player.label,
                          server: message.server,
                          time: message.receivedAt,
                          messages: [message.text])
    }
}

// MARK: - Distress calls in Parallax's own words (SSS-349)

/// What the words of a distress call need to know about the game.
struct DistressNames {
    /// A planet's full name, by number.
    var planet: (Int) -> String?
    /// A ship's "R3", by slot.
    var ship: (Int) -> String?
    /// Armies on a planet, when the caller's team can see them.
    var armiesAt: (Int) -> Int?
    /// The caller's ship class.
    var senderShip: ShipType?
}

/// A received RCD call in Parallax's own plain words. Classic clients each
/// word calls their own way from the same binary call; these are written
/// for Parallax, not copied from COW. "R3" names a ship, planets get their
/// full names.
enum DistressWording {

    /// The line the message list shows: the server's address (" F1->FED  ")
    /// and the call's words.
    static func line(for call: Distress, message: ReceivedMessage, names: DistressNames,
                     filter: (String) -> String = NetrekMath.sanitizeString) -> String {
        let addressBytes = message.body.prefix(Distress.addressLength).prefix { $0 != 0 }
        let address = filter(String(decoding: addressBytes, as: UTF8.self))
        return address.padding(toLength: Distress.addressLength, withPad: " ", startingAt: 0)
            + sentence(call, names: names)
    }

    static func sentence(_ call: Distress, names: DistressNames) -> String {
        let planet = names.planet(call.targetPlanet) ?? "the planet"
        let nearPlanet = names.planet(call.nearestPlanet) ?? "here"
        let player = names.ship(call.targetPlayer) ?? "a ship"
        let enemy = names.ship(call.targetEnemy) ?? "an enemy"
        let friend = names.ship(call.targetFriend) ?? "a friend"
        let state = "shields \(call.shields)%, damage \(call.damage)%, fuel \(call.fuel)%"
        let armiesThere = names.armiesAt(call.targetPlanet)

        switch call.type {
        case .generic:
            var parts = ["Help!"]
            var detail: [String] = []
            if let ship = names.senderShip { detail.append(ship.name) }
            detail += [state, armies(call.armies)]
            if call.enginesOverheated { detail.append("engines too hot") }
            if call.weaponsOverheated { detail.append("weapons too hot") }
            parts.append(detail.joined(separator: ", "))
            return parts.joined(separator: " ")
        case .help1, .help2:
            return "Help me! " + capitalised(state) + ", " + armies(call.armies)
        case .carrying:
            let who = names.senderShip == .starbase ? "Starbase carrying" : "Carrying"
            return call.armies == 0 ? "\(who) no armies" : "\(who) \(armies(call.armies))"
        case .take:
            let there = armiesThere.map { ", \($0) there" } ?? ""
            return "Taking \(planet) with \(armies(call.armies))\(there)"
        case .bomb:
            return "Help bomb \(planet)" + (armiesThere.map { ", \(armies($0)) there" } ?? "")
        case .bombing:
            return "Bombing \(planet)" + (armiesThere.map { ", \(armies($0)) there" } ?? "")
        case .spaceControl:
            return "Help hold space at \(planet)"
        case .controlling:
            return "Holding space at \(planet)"
        case .savePlanet:
            return "Emergency at \(planet)!"
        case .asbomb:
            return "Don't bomb \(planet), leave it to me"
        case .pop:
            return armiesThere.map { "\(planet) has \(armies($0))" } ?? "Armies on \(planet)!"
        case .ogg:
            return "Help attack \(player) near \(planet)"
        case .ogging:
            return "Attacking \(enemy)"
        case .escorting:
            return "Escorting \(friend) (\(state))"
        case .baseOgg:
            return "Attack the starbase with \(friend) now!"
        case .asw:
            return "Stopping \(player) from bombing near \(nearPlanet)"
        case .freeBeer:
            return "\(player) is an easy kill"
        case .noGas:
            return "\(player) near \(planet) is out of fuel"
        case .crippled:
            return "\(player) near \(planet) is badly damaged"
        case .pickup:
            return "\(player) picked up armies near \(planet)"
        case .doing1, .doing2, .other1, .other2, .rcm:
            let carrying = call.armies > 0 ? " with \(armies(call.armies))" : ""
            return "At \(planet)\(carrying) (\(state))"
        }
    }

    private static func armies(_ count: Int) -> String {
        count == 1 ? "1 army" : "\(count) armies"
    }

    private static func capitalised(_ text: String) -> String {
        text.prefix(1).uppercased() + text.dropFirst()
    }
}

extension ChatSafety {
    /// Shows a received RCD call in Parallax's words in place of the
    /// classic text the package put in the message list (SSS-349). The
    /// package adds that text just before it reports the call, on the same
    /// queue, so it is the list's last line; any other line is left alone.
    func showDistress(_ call: Distress, message: ReceivedMessage, in universe: Universe,
                      messages: [String]? = nil) {
        let list = messages ?? universe.messages
        guard let classic = universe.defaultText(for: call).map(NetrekMath.sanitizeString),
              list.last == classic else { return }
        reword(messageAt: list.count - 1, as: DistressWording.line(for: call, message: message,
                                                                    names: universe.distressNames(for: call)))
    }
}

extension Universe {
    /// Names for the words of `call`, from what this universe knows.
    func distressNames(for call: Distress) -> DistressNames {
        let lookup = distressLookup
        let senderTeam = players[safe: call.sender].map { UInt8($0.team.rawValue) } ?? 0
        return DistressNames(
            planet: { [weak self] in self?.planets[safe: $0]?.name },
            ship: { [weak self] slot in
                self?.players[safe: slot].map { NetrekMath.slotLabel(team: $0.team, slot: slot) }
            },
            armiesAt: { lookup.planetArmies($0, senderTeam) },
            senderShip: players[safe: call.sender]?.ship)
    }
}

// MARK: - The game's message line (SSS-366)

/// On Apple TV and iPad the game shows the last message on one line over
/// the map. It fades about 6 seconds after the message arrives, and the next
/// message brings it back. Only the line fades: the Messages history keeps
/// every message.
enum MessageLineFade {
    nonisolated static let visibleFor: TimeInterval = 6

    nonisolated static func shows(receivedAt: Date?, now: Date) -> Bool {
        secondsLeft(receivedAt: receivedAt, now: now) > 0
    }

    nonisolated static func secondsLeft(receivedAt: Date?, now: Date) -> TimeInterval {
        guard let receivedAt else { return 0 }
        return max(0, visibleFor - now.timeIntervalSince(receivedAt))
    }
}

/// The last message for the game's message line. `content` gets the
/// newest message's text (empty when there is none) and whether it still
/// shows; it turns false, inside an animation, once the line fades.
struct FadingMessageLine<Content: View>: View {
    @ObservedObject private var chatSafety = ChatSafety.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var now = Date()
    @ViewBuilder let content: (String, Bool) -> Content

    var body: some View {
        let message = chatSafety.lastVisibleMessage
        let shows = MessageLineFade.shows(receivedAt: message?.receivedAt, now: now)
        // One stack, so the task runs once even when `content` is an
        // empty ForEach.
        VStack(spacing: 12) { content(message?.text ?? "", shows) }
            .task(id: message?.id) {
                now = Date()
                let wait = MessageLineFade.secondsLeft(receivedAt: message?.receivedAt, now: now)
                guard wait > 0 else { return }
                try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.8)) { now = Date() }
            }
    }
}
