//
//  LostServerTests.swift
//  ParallaxCoreTests
//
//  An online game must never freeze in silence (SSS-311). When the
//  server's data can't be read, the server closes the connection, a
//  receive fails, or nothing arrives for 10 seconds, the app leaves the
//  server and the server list says why.
//

import XCTest
import NetrekProtocol
@testable import Parallax
import SinglePlayerAPI

final class LostServerMessageTests: XCTestCase {

    func testUnreadableData_NamesThePacketType() {
        XCTAssertEqual(LostServer.unreadableData(packetType: 47).message,
                       "Lost the server's data (packet type 47).")
    }

    func testServerClosed() {
        XCTAssertEqual(LostServer.serverClosed.message, "The server closed the connection.")
    }

    func testReceiveFailed() {
        XCTAssertEqual(LostServer.receiveFailed.message, "The connection to the server failed.")
    }

    func testSilence() {
        XCTAssertEqual(LostServer.silence.message,
                       "Lost contact with the server. Nothing arrived from it for 10 seconds.")
    }

    func testMessages_UsePlainPunctuation() {
        let all: [LostServer] = [.unreadableData(packetType: 0), .serverClosed, .receiveFailed, .silence]
        for lost in all {
            XCTAssertFalse(lost.message.contains("\u{2014}"), "no em-dashes: \(lost.message)")
            XCTAssertTrue(lost.message.hasSuffix("."))
        }
    }

    func testFromThePackagesConnectionEnd() {
        XCTAssertEqual(LostServer(.serverClosed), .serverClosed)
        XCTAssertEqual(LostServer(.receiveFailed("POSIX 54")), .receiveFailed)
        XCTAssertEqual(LostServer(.connectionFailed("POSIX 61")), .receiveFailed)
    }

    // MARK: - The server's last words (review finding 8)

    func testANoticeFromTheLastFewSeconds_IsKept() {
        let now = Date()
        let notice = ServerNotice(text: "Server is shutting down", receivedAt: now.addingTimeInterval(-2))
        XCTAssertEqual(LostServer.lastWords(notice, now: now), "Server is shutting down")
    }

    func testAnOldNotice_IsNot() {
        let now = Date()
        let notice = ServerNotice(text: "Welcome", receivedAt: now.addingTimeInterval(-LostServer.lastWordsWindow - 1))
        XCTAssertNil(LostServer.lastWords(notice, now: now))
    }

    func testNoNoticeOrBlankText_IsNothing() {
        XCTAssertNil(LostServer.lastWords(nil, now: Date()))
        XCTAssertNil(LostServer.lastWords(ServerNotice(text: "  \n", receivedAt: Date()), now: Date()))
    }

    func testTheNotice_IsTrimmed() {
        XCTAssertEqual(LostServer.lastWords(ServerNotice(text: " Ghostbusted.\n", receivedAt: Date()), now: Date()),
                       "Ghostbusted.")
    }
}

final class ServerWatchdogTests: XCTestCase {

    func testOnlineGame_TwoHundredQuietTicks_IsLostContact() {
        XCTAssertTrue(ServerWatchdog.hasLostContact(quietTicks: 200, isLocalGame: false, gameState: .gameActive))
        XCTAssertTrue(ServerWatchdog.hasLostContact(quietTicks: 500, isLocalGame: false, gameState: .gameActive))
    }

    func testOnlineGame_UnderTheLimit_IsFine() {
        XCTAssertFalse(ServerWatchdog.hasLostContact(quietTicks: 199, isLocalGame: false, gameState: .gameActive))
    }

    func testLocalGame_IsNeverWatched() {
        XCTAssertFalse(ServerWatchdog.hasLostContact(quietTicks: 10_000, isLocalGame: true, gameState: .gameActive),
                       "missions and Skirmish run on the built-in server, which can be paused")
    }

    func testOnlyAGameInPlay_IsWatched() {
        // Outside play the server sends only what changes, so quiet is normal.
        for state in [GameState.noServerSelected, .serverSelected, .serverConnected, .serverSlotFound, .loginAccepted] {
            XCTAssertFalse(ServerWatchdog.hasLostContact(quietTicks: 10_000, isLocalGame: false, gameState: state),
                           "\(state)")
        }
    }

    func testLimit_IsTenSecondsOfTheTwentyHertzTimer() {
        XCTAssertEqual(ServerWatchdog.silenceTicks, 200)
        XCTAssertEqual(ServerWatchdog.silenceSeconds, 10)
    }
}

final class PacketSilenceTests: XCTestCase {

    func testFirstLook_StartsAtZero() {
        var silence = PacketSilence()
        XCTAssertEqual(silence.quietTicks(count: 5, watching: true), 0)
    }

    func testEveryTickWithNoNewPackets_Counts() {
        var silence = PacketSilence()
        _ = silence.quietTicks(count: 5, watching: true)
        for _ in 0..<6 { _ = silence.quietTicks(count: 5, watching: true) }
        XCTAssertEqual(silence.quietTicks(count: 5, watching: true), 7)
    }

    func testANewBatch_StartsAgain() {
        var silence = PacketSilence()
        _ = silence.quietTicks(count: 5, watching: true)
        _ = silence.quietTicks(count: 5, watching: true)
        XCTAssertEqual(silence.quietTicks(count: 6, watching: true), 0)
        XCTAssertEqual(silence.quietTicks(count: 6, watching: true), 1)
    }

    func testNotWatching_StaysAtZero() {
        // Entering a game starts fresh, not with ticks from team select.
        var silence = PacketSilence()
        for _ in 0..<300 { XCTAssertEqual(silence.quietTicks(count: 5, watching: false), 0) }
        XCTAssertEqual(silence.quietTicks(count: 5, watching: true), 0)
        XCTAssertEqual(silence.quietTicks(count: 5, watching: true), 1)
    }

    func testCounterReset_CountsAsNews() {
        var silence = PacketSilence()
        _ = silence.quietTicks(count: 900, watching: true)
        _ = silence.quietTicks(count: 900, watching: true)
        XCTAssertEqual(silence.quietTicks(count: 0, watching: true), 0)
    }

    func testAThrottledTimer_CannotReachTheLimitWhilePacketsArrive() {
        // Mac App Nap: the 20 Hz timer slows to a crawl, so whole seconds
        // pass between ticks. The packets queued meanwhile still move the
        // count, so each tick sees news and nothing is counted, however
        // long the wall clock says it has been.
        var silence = PacketSilence()
        var count = 0
        for _ in 0..<1000 {
            count += 3   // several batches arrived between two slow ticks
            let quiet = silence.quietTicks(count: count, watching: true)
            XCTAssertFalse(ServerWatchdog.hasLostContact(quietTicks: quiet, isLocalGame: false, gameState: .gameActive))
        }
    }

    func testOneSlowTickWithNoPacketYet_IsOneTickNotTenSeconds() {
        // The case the clock got wrong: a tick that fires before the queued
        // packets are read, long after the last one. Counting time called
        // that ten seconds of silence; counting ticks calls it one.
        var silence = PacketSilence()
        _ = silence.quietTicks(count: 5, watching: true)
        let quiet = silence.quietTicks(count: 5, watching: true)
        XCTAssertEqual(quiet, 1)
        XCTAssertFalse(ServerWatchdog.hasLostContact(quietTicks: quiet, isLocalGame: false, gameState: .gameActive))
    }
}

/// Stands in for a TcpReader, so no test opens a socket. It calls its
/// delegate the way a TcpReader's callbacks do: from another queue, which
/// the manager hops to main.
nonisolated final class FakeServerReader: ServerReader, @unchecked Sendable {
    let hostname: String
    let delegate: NetworkDelegateExtended
    private(set) var resets = 0
    private(set) var sent: [Data] = []
    /// What resetConnection() reports afterwards. The package reports
    /// nothing; an older one reported both, which is how the app lost the
    /// reason (review finding 1), so the default here is the worst case.
    var reportsOnReset: [ConnectionEnd?] = [.receiveFailed("ECANCELED"), nil]

    init(hostname: String, delegate: NetworkDelegateExtended) {
        self.hostname = hostname
        self.delegate = delegate
    }

    func send(content: Data) { sent.append(content) }
    func receive() {}
    func resetConnection() {
        resets += 1
        for report in reportsOnReset { deliver(report) }
    }

    /// nil is a `connectionStateChanged(connected: false)`.
    func deliver(_ end: ConnectionEnd?) {
        if let end { delegate.connectionEnded(end) } else { delegate.connectionStateChanged(connected: false) }
    }
}

@MainActor
private func settle() async {
    for _ in 0..<50 { await Task.yield() }
}

final class LostServerConnectionTests: XCTestCase {

    @MainActor
    private func onlineGame() -> (ServerConnectionManager, GameStateManager) {
        let connection = ServerConnectionManager()
        let state = GameStateManager()
        connection.gameStateManager = state
        state.connectionManager = connection
        state.newGameState(.gameActive)
        return (connection, state)
    }

    /// A manager with a fake reader that has reached play.
    @MainActor
    private func connectedGame(host: String = "netrek.example") -> (ServerConnectionManager, GameStateManager, FakeServerReader) {
        let connection = ServerConnectionManager()
        let state = GameStateManager()
        connection.gameStateManager = state
        state.connectionManager = connection
        var made: FakeServerReader?
        connection.makeReader = { host, _, delegate in
            let reader = FakeServerReader(hostname: host, delegate: delegate)
            made = reader
            return reader
        }
        XCTAssertTrue(connection.connectToServer(hostname: host, port: 2592))
        state.newGameState(.gameActive)
        return (connection, state, made!)
    }

    override func tearDown() {
        Universe.universe.reset()
        super.tearDown()
    }

    @MainActor
    func testUnreadableStream_LeavesTheServerAndSaysWhy() {
        let (connection, state) = onlineGame()
        let packet = UnreadablePacket(packetType: 47, reason: .variableLength, streamOffset: 4096,
                                      previousPacketType: 4, leadingBytes: [47, 1, 2])

        connection.packetStreamUnreadable(packet)

        XCTAssertEqual(state.gameState, .noServerSelected)
        XCTAssertEqual(connection.lostServer, .unreadableData(packetType: 47))
        XCTAssertEqual(state.gameScreen, .playOnline, "the reason shows on the server list")
    }

    @MainActor
    func testServerClosed_LeavesTheServerAndSaysWhy() {
        let (connection, state) = onlineGame()

        connection.lose(.serverClosed, detail: "test")

        XCTAssertEqual(state.gameState, .noServerSelected)
        XCTAssertEqual(connection.lostServer, .serverClosed)
        XCTAssertEqual(state.gameScreen, .playOnline)
    }

    @MainActor
    func testConnectionEnded_ArrivesOnTheMainActor() async {
        let (connection, state, reader) = connectedGame()

        DispatchQueue.global().async { reader.deliver(.receiveFailed("POSIX 54")) }
        for _ in 0..<200 where state.gameState != .noServerSelected {
            await Task.yield()
        }

        XCTAssertEqual(state.gameState, .noServerSelected)
        XCTAssertEqual(connection.lostServer, .receiveFailed)
    }

    // MARK: - Review finding 1: the reason must reach the server list

    @MainActor
    func testUnreadableData_TheReaderEndingAfterwards_StaysOnTheServerList() async {
        let (connection, state, reader) = connectedGame()
        let packet = UnreadablePacket(packetType: 47, reason: .variableLength, streamOffset: 0,
                                      previousPacketType: nil, leadingBytes: [47])

        connection.packetStreamUnreadable(packet)
        await settle()   // the reader's own end and cancel arrive now

        XCTAssertEqual(reader.resets, 1)
        XCTAssertEqual(state.gameState, .noServerSelected)
        XCTAssertEqual(state.gameScreen, .playOnline, "the reason shows on the server list, not the Play menu")
        XCTAssertEqual(connection.lostServer, .unreadableData(packetType: 47))
    }

    @MainActor
    func testSilence_TheReaderEndingAfterwards_StaysOnTheServerList() async {
        let (connection, state, _) = connectedGame()

        connection.lose(.silence, detail: "test")
        await settle()

        XCTAssertEqual(state.gameScreen, .playOnline)
        XCTAssertEqual(connection.lostServer, .silence)
    }

    @MainActor
    func testServerClosed_ThroughTheReader_StaysOnTheServerList() async {
        let (connection, state, reader) = connectedGame()

        reader.deliver(.serverClosed)
        await settle()

        XCTAssertEqual(state.gameScreen, .playOnline)
        XCTAssertEqual(connection.lostServer, .serverClosed)
    }

    // MARK: - Review finding 7: an old reader's late news

    @MainActor
    func testALateEndFromAnOldReader_LeavesTheNewConnectionAlone() async {
        let (connection, state, old) = connectedGame(host: "old.example")
        old.reportsOnReset = []
        state.newGameState(.noServerSelected)
        var newReader: FakeServerReader?
        connection.makeReader = { host, _, delegate in
            let reader = FakeServerReader(hostname: host, delegate: delegate)
            newReader = reader
            return reader
        }
        XCTAssertTrue(connection.connectToServer(hostname: "new.example", port: 2592))
        state.newGameState(.gameActive)

        old.deliver(.serverClosed)
        old.deliver(nil)
        await settle()

        XCTAssertEqual(state.gameState, .gameActive, "the old reader's end is not this game's")
        XCTAssertNil(connection.lostServer)
        XCTAssertEqual(newReader?.resets, 0)
        XCTAssertEqual(connection.connectedServerHostname, "new.example")
    }

    @MainActor
    func testDataFromAnOldReader_IsNotRead() async {
        let (connection, state, old) = connectedGame(host: "old.example")
        old.reportsOnReset = []
        state.newGameState(.noServerSelected)
        connection.makeReader = { host, _, delegate in FakeServerReader(hostname: host, delegate: delegate) }
        XCTAssertTrue(connection.connectToServer(hostname: "new.example", port: 2592))
        let before = Universe.universe.serverUpdate.count

        old.delegate.gotData(data: Data([20, 1, 2, 0]), from: "old.example", port: 2592)
        await settle()

        XCTAssertEqual(Universe.universe.serverUpdate.count, before)
    }

    // MARK: - Review finding 8: the server's goodbye

    @MainActor
    func testAWarningJustBeforeTheClose_IsKeptUnderTheReason() async {
        let (connection, state, reader) = connectedGame()
        connection.analyzer?.analyze(incomingData: Self.spWarning("Server is shutting down"))

        reader.deliver(.serverClosed)
        await settle()

        XCTAssertEqual(state.gameScreen, .playOnline)
        XCTAssertEqual(connection.lostServer, .serverClosed)
        XCTAssertEqual(connection.lostServerLastWords, "Server is shutting down")
    }

    @MainActor
    func testNoWarning_NoSecondLine() async {
        let (connection, _, reader) = connectedGame()
        reader.deliver(.serverClosed)
        await settle()
        XCTAssertNil(connection.lostServerLastWords)
    }

    private static func spWarning(_ text: String) -> Data {
        var data = Data([10, 0, 0, 0])
        var body = Data(text.utf8.prefix(79))
        body.append(Data(repeating: 0, count: 80 - body.count))
        data.append(body)
        return data
    }

    // MARK: - Review finding 3: a local game reads on after a bad packet

    @MainActor
    func testLocalAnalyzer_DropsABadBatch_OnlineStops() {
        let connection = ServerConnectionManager()
        let state = GameStateManager()
        connection.gameStateManager = state
        state.connectionManager = connection
        XCTAssertTrue(connection.connectToGame(.mission(id: "local"),
                                                   provider: FakeSinglePlayerProvider(missions: [MissionFixtures.basicMission(id: "local")])))
        XCTAssertEqual(connection.analyzer?.unreadablePolicy, .dropBatch,
                       "the built-in server sends whole packets per flush, so the next batch is readable")
        connection.resetConnection()

        let online = connectedGame().0
        XCTAssertEqual(online.analyzer?.unreadablePolicy, .stopReading)
    }

    @MainActor
    func testLocalGame_IsNotLeftOrBlamed() {
        let (connection, state) = onlineGame()
        state.inTrainingMission = true

        connection.lose(.silence, detail: "test")

        XCTAssertEqual(state.gameState, .gameActive)
        XCTAssertNil(connection.lostServer)
    }

    @MainActor
    func testAlreadyLeft_NothingChanges() {
        let connection = ServerConnectionManager()
        let state = GameStateManager()
        connection.gameStateManager = state

        connection.lose(.serverClosed, detail: "test")

        XCTAssertNil(connection.lostServer, "a leave the player made is not a lost server")
        XCTAssertEqual(state.gameScreen, .noServerSelected)
    }

    @MainActor
    func testTheNextConnection_ClearsTheReason() {
        let (connection, state, _) = connectedGame()
        connection.analyzer?.analyze(incomingData: Self.spWarning("bye"))
        connection.lose(.serverClosed, detail: "test")
        XCTAssertNotNil(connection.lostServer)
        XCTAssertNotNil(connection.lostServerLastWords)

        var opened: [String] = []
        connection.makeReader = { host, _, delegate in
            opened.append(host)
            return FakeServerReader(hostname: host, delegate: delegate)
        }
        _ = connection.connectToServer(hostname: "127.0.0.1", port: 2592)

        XCTAssertEqual(opened, ["127.0.0.1"], "a fake reader, so no socket opens")
        XCTAssertNil(connection.lostServer)
        XCTAssertNil(connection.lostServerLastWords)
        XCTAssertEqual(state.gameState, .serverSelected)
        connection.resetConnection()
    }
}
