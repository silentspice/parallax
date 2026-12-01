//
//  LostServer.swift
//  Parallax
//
//  Why an online game ended without the player leaving it, and the
//  watchdog that notices a server gone quiet (SSS-311). Before this, each
//  of these froze the game on its last frame with nothing said.
//

import Foundation
import NetrekProtocol

/// Why the app left an online server on its own. Shown on the server list.
enum LostServer: Equatable {
    /// PacketAnalyzer met a packet it could not size, so it lost its place.
    case unreadableData(packetType: UInt8)
    /// The server closed the connection.
    case serverClosed
    /// A receive failed, or the connection itself did.
    case receiveFailed
    /// Nothing arrived for `ServerWatchdog.silenceTicks` timer ticks in play.
    case silence

    init(_ end: ConnectionEnd) {
        switch end {
        case .serverClosed: self = .serverClosed
        case .receiveFailed, .connectionFailed: self = .receiveFailed
        }
    }

    /// How old the server's last warning can be and still count as its
    /// goodbye: the text that came just before it closed.
    static let lastWordsWindow: TimeInterval = 5

    /// The server's last warning (or SP_BADVERSION text), when it came in
    /// the last few seconds, for a second line under the reason. The
    /// message board is cleared on leaving, so this is the one place it
    /// can still be read.
    static func lastWords(_ notice: ServerNotice?, now: Date) -> String? {
        guard let notice, now.timeIntervalSince(notice.receivedAt) <= lastWordsWindow else { return nil }
        let text = notice.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    var message: String {
        switch self {
        case .unreadableData(let type):
            return "Lost the server's data (packet type \(type))."
        case .serverClosed:
            return "The server closed the connection."
        case .receiveFailed:
            return "The connection to the server failed."
        case .silence:
            return "Lost contact with the server. Nothing arrived from it for \(ServerWatchdog.silenceSeconds) seconds."
        }
    }
}

/// When silence from the server means it is gone.
enum ServerWatchdog {
    /// A classic server sends something on every update during play (it
    /// forces an SP_YOU when there is nothing else, ntserv/socket.c
    /// updateClient), many times a second.
    ///
    /// The limit counts ticks of the 20 Hz game timer, not seconds. When a
    /// Mac window is hidden, App Nap slows the timer, and a tick can come
    /// long after the last one, before the packets queued meanwhile are
    /// read. Measured in seconds that looked like silence and left a
    /// healthy server. A slowed timer only takes longer to count.
    static let silenceTicks = 200

    /// `silenceTicks` at full speed, for the message.
    static var silenceSeconds: Int { silenceTicks / UPDATE_RATE }

    /// Only an online game in play is watched. Missions and Skirmish run on
    /// the built-in server, which pauses; outside play a server sends only
    /// what changes, so quiet there is normal.
    static func hasLostContact(quietTicks: Int, isLocalGame: Bool, gameState: GameState) -> Bool {
        gameState == .gameActive && !isLocalGame && quietTicks >= silenceTicks
    }
}

/// Timer ticks since `Universe.serverUpdate` last moved.
struct PacketSilence {
    private var lastCount: Int?
    private var quiet = 0
    private var wasWatching = false

    /// Call once per tick. `watching` false holds the count at zero, so a
    /// game starts with a fresh limit. Any change in the count, a reset
    /// too, is news.
    mutating func quietTicks(count: Int, watching: Bool) -> Int {
        if !watching || !wasWatching || count != lastCount {
            lastCount = count
            quiet = 0
        } else {
            quiet += 1
        }
        wasWatching = watching
        return quiet
    }
}
