//
//  ChatSettingsSyncTests.swift
//  ParallaxCoreTests
//
//  iCloud sync of the chat settings (SSS-285): two devices' mute lists
//  merge, an unmute beats an older mute, the newest switch change wins, a
//  device with no iCloud still works, and with "Sync Chat Settings with
//  iCloud" off nothing is read from or written to iCloud.
//

import XCTest
@testable import Parallax

/// Stands in for NSUbiquitousKeyValueStore. Two stores built on one
/// FakeCloud are two devices on one Apple Account.
final class FakeCloud: KeyValueSyncStore {
    var values: [String: Data] = [:]
    private(set) var reads = 0
    private(set) var writes = 0
    private(set) var syncs = 0

    func data(forKey key: String) -> Data? {
        reads += 1
        return values[key]
    }

    func set(_ data: Data?, forKey key: String) {
        writes += 1
        values[key] = data
    }

    func synchronize() -> Bool {
        syncs += 1
        return true
    }
}

@MainActor
final class ChatSettingsSyncTests: XCTestCase {

    private var suites: [String] = []
    private var clock = Date(timeIntervalSince1970: 1_800_000_000)

    override func tearDown() {
        for suite in suites {
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        }
        suites = []
        super.tearDown()
    }

    /// A fresh device with its own local settings.
    private func makeDefaults(_ name: String) -> UserDefaults {
        let suite = "ChatSettingsSyncTests.\(name)"
        suites.append(suite)
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    private func makeStore(_ defaults: UserDefaults, cloud: KeyValueSyncStore?) -> ChatSettingsStore {
        ChatSettingsStore(defaults: defaults, cloud: cloud) { [unowned self] in self.clock }
    }

    private func tick() {
        clock = clock.addingTimeInterval(60)
    }

    private let rude = MutedPlayer(name: "Rude", server: "pickled.netrek.org")
    private let spam = MutedPlayer(name: "Spam", server: "pickled.netrek.org")

    // MARK: - Merging

    func testTwoDevicesMutes_Merge() {
        let cloud = FakeCloud()
        let mac = makeStore(makeDefaults("mac"), cloud: cloud)
        let iPad = makeStore(makeDefaults("ipad"), cloud: cloud)

        mac.setMuted(rude, true)
        tick()
        iPad.setMuted(spam, true)
        mac.pullFromCloud()

        XCTAssertEqual(mac.state.mutedPlayers, [rude, spam])
        XCTAssertEqual(iPad.state.mutedPlayers, [rude, spam])
    }

    func testUnmute_BeatsAnOlderMute() {
        let cloud = FakeCloud()
        let mac = makeStore(makeDefaults("mac"), cloud: cloud)
        let iPad = makeStore(makeDefaults("ipad"), cloud: cloud)

        mac.setMuted(rude, true)
        iPad.pullFromCloud()
        tick()
        iPad.setMuted(rude, false)
        mac.pullFromCloud()

        XCTAssertTrue(mac.state.mutedPlayers.isEmpty, "The newer unmute sticks on the other device")
        XCTAssertTrue(iPad.state.mutedPlayers.isEmpty)
    }

    func testAnOlderUnmute_DoesNotUndoANewerMute() {
        let unmute = MuteEntry(player: rude, isMuted: false, changed: Date(timeIntervalSince1970: 100))
        let mute = MuteEntry(player: rude, isMuted: true, changed: Date(timeIntervalSince1970: 200))
        let older = ChatSettingsState(mutes: [unmute])
        let newer = ChatSettingsState(mutes: [mute])
        XCTAssertEqual(older.merged(with: newer).mutedPlayers, [rude])
        XCTAssertEqual(newer.merged(with: older).mutedPlayers, [rude])
    }

    func testSwitch_NewestChangeWins() {
        let cloud = FakeCloud()
        let mac = makeStore(makeDefaults("mac"), cloud: cloud)
        let iPad = makeStore(makeDefaults("ipad"), cloud: cloud)

        mac.setShowsPlayerChat(false)
        iPad.pullFromCloud()
        XCTAssertFalse(iPad.state.showsPlayerChat)

        tick()
        iPad.setShowsPlayerChat(true)
        mac.pullFromCloud()
        XCTAssertTrue(mac.state.showsPlayerChat)
    }

    func testANewDevice_DoesNotResetTheSwitch() {
        let cloud = FakeCloud()
        let mac = makeStore(makeDefaults("mac"), cloud: cloud)
        mac.setShowsPlayerChat(false)

        // A device that never touched the switch has only the default.
        let tv = makeStore(makeDefaults("tv"), cloud: cloud)
        XCTAssertFalse(tv.state.showsPlayerChat)
        XCTAssertFalse(makeStore(makeDefaults("mac"), cloud: cloud).state.showsPlayerChat)
    }

    func testExternalChange_PullsTheOtherDevicesChanges() {
        let cloud = FakeCloud()
        let mac = makeStore(makeDefaults("mac"), cloud: cloud)
        let iPad = makeStore(makeDefaults("ipad"), cloud: cloud)
        var changes = 0
        mac.onChange = { changes += 1 }

        iPad.setMuted(rude, true)
        mac.handleExternalChange(reason: NSUbiquitousKeyValueStoreServerChange,
                                 changedKeys: [ChatSettingsStore.storageKey])

        XCTAssertEqual(mac.state.mutedPlayers, [rude])
        XCTAssertEqual(changes, 1)
    }

    func testExternalChange_ForOtherKeys_IsIgnored() {
        let cloud = FakeCloud()
        let mac = makeStore(makeDefaults("mac"), cloud: cloud)
        let readsBefore = cloud.reads
        mac.handleExternalChange(reason: NSUbiquitousKeyValueStoreServerChange, changedKeys: ["somethingElse"])
        XCTAssertEqual(cloud.reads, readsBefore)
    }

    // MARK: - No iCloud

    func testLocalOnlyDevice_StillWorks() {
        let defaults = makeDefaults("local")
        let store = makeStore(defaults, cloud: nil)
        store.setMuted(rude, true)
        store.setShowsPlayerChat(false)

        let later = makeStore(defaults, cloud: nil)
        XCTAssertEqual(later.state.mutedPlayers, [rude])
        XCTAssertFalse(later.state.showsPlayerChat)
    }

    func testSyncOff_NothingIsReadOrWritten() {
        let cloud = FakeCloud()
        cloud.values[ChatSettingsStore.storageKey] = try? JSONEncoder().encode(
            ChatSettingsState(mutes: [MuteEntry(player: spam, isMuted: true, changed: clock)]))
        let defaults = makeDefaults("off")
        defaults.set(false, forKey: ChatSettingsStore.syncKey)

        let store = makeStore(defaults, cloud: cloud)
        store.setMuted(rude, true)
        store.setShowsPlayerChat(false)
        store.pullFromCloud()
        store.handleExternalChange(reason: NSUbiquitousKeyValueStoreServerChange,
                                   changedKeys: [ChatSettingsStore.storageKey])

        XCTAssertEqual(cloud.reads, 0)
        XCTAssertEqual(cloud.writes, 0)
        XCTAssertEqual(cloud.syncs, 0)
        XCTAssertEqual(store.state.mutedPlayers, [rude], "The iCloud copy's mute is not read")
    }

    func testSyncSwitch_IsOnByDefault_AndTurningItOnMerges() {
        let cloud = FakeCloud()
        let iPad = makeStore(makeDefaults("ipad"), cloud: cloud)
        XCTAssertTrue(iPad.syncsWithICloud)
        iPad.setMuted(spam, true)

        let defaults = makeDefaults("mac")
        defaults.set(false, forKey: ChatSettingsStore.syncKey)
        let mac = makeStore(defaults, cloud: cloud)
        mac.setMuted(rude, true)
        XCTAssertEqual(mac.state.mutedPlayers, [rude])

        mac.syncsWithICloud = true
        XCTAssertEqual(mac.state.mutedPlayers, [rude, spam])
        iPad.pullFromCloud()
        XCTAssertEqual(iPad.state.mutedPlayers, [rude, spam])
    }

    func testLaunch_Synchronizes() {
        let cloud = FakeCloud()
        _ = makeStore(makeDefaults("mac"), cloud: cloud)
        XCTAssertEqual(cloud.syncs, 1)
    }

    // MARK: - iCloud account and quota

    func testAccountChange_TakesTheNewAccountsSettings() {
        let cloud = FakeCloud()
        let mac = makeStore(makeDefaults("mac"), cloud: cloud)
        mac.setMuted(rude, true)

        // Signed in to another Apple Account, which has its own list.
        cloud.values[ChatSettingsStore.storageKey] = try? JSONEncoder().encode(
            ChatSettingsState(mutes: [MuteEntry(player: spam, isMuted: true, changed: clock)]))
        mac.handleExternalChange(reason: NSUbiquitousKeyValueStoreAccountChange, changedKeys: nil)

        XCTAssertEqual(mac.state.mutedPlayers, [spam], "One account's mutes don't carry into another's")
    }

    func testAccountChange_ToAnEmptyAccount_KeepsThisDevicesSettings() {
        let cloud = FakeCloud()
        let mac = makeStore(makeDefaults("mac"), cloud: cloud)
        mac.setMuted(rude, true)
        cloud.values = [:]
        mac.handleExternalChange(reason: NSUbiquitousKeyValueStoreAccountChange, changedKeys: nil)
        XCTAssertEqual(mac.state.mutedPlayers, [rude])
    }

    func testQuotaViolation_KeepsMutes_DropsOldUnmutes() {
        let cloud = FakeCloud()
        let mac = makeStore(makeDefaults("mac"), cloud: cloud)
        mac.setMuted(spam, true)
        mac.setMuted(spam, false)
        mac.setMuted(rude, true)
        clock = clock.addingTimeInterval(400 * 24 * 3600)

        mac.handleExternalChange(reason: NSUbiquitousKeyValueStoreQuotaViolationChange, changedKeys: nil)

        XCTAssertEqual(mac.state.mutedPlayers, [rude])
        XCTAssertEqual(mac.state.mutes.map(\.player), [rude], "Unmutes over a year old are dropped to save room")
    }

    // MARK: - ChatSafety uses it

    func testChatSafety_MutesAndUnmutesAnyServer() {
        let safety = ChatSafety(universe: nil, defaults: makeDefaults("safety"), cloud: FakeCloud())
        safety.serverName = { "pickled.netrek.org" }
        safety.mute(ChatFixture.rude)
        let saved = MutedPlayer(name: "Rude", server: "pickled.netrek.org", login: "rude")
        XCTAssertEqual(safety.muted, [saved])

        // From Settings, outside a game, by name, login and server.
        safety.serverName = { nil }
        safety.unmute(saved)
        XCTAssertTrue(safety.muted.isEmpty)
    }

    func testChatSafety_FollowsAnotherDevicesChange() {
        let cloud = FakeCloud()
        let safety = ChatSafety(universe: nil, defaults: makeDefaults("safety"), cloud: cloud)
        let other = makeStore(makeDefaults("other"), cloud: cloud)
        tick()
        other.setMuted(rude, true)
        other.setShowsPlayerChat(false)

        safety.settings.handleExternalChange(reason: NSUbiquitousKeyValueStoreServerChange,
                                             changedKeys: [ChatSettingsStore.storageKey])

        XCTAssertEqual(safety.muted, [rude])
        XCTAssertFalse(safety.showsPlayerChat)
    }
}
