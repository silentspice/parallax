//
//  LoginInformationControllerTests.swift
//  ParallaxCoreTests
//
//  The player's name and password stores (SSS-286): the name syncs between
//  devices through iCloud, a chosen name keeps its password, Play as Guest
//  reaches every device, a name from an older build keeps working, and the
//  name screen's answers are remembered. Every store here is a fake or a
//  throwaway UserDefaults suite, never the real ones (SSS-217).
//

import XCTest
import NetrekProtocol
@testable import Parallax

@MainActor
final class LoginInformationControllerTests: XCTestCase {

    private var suites: [String] = []
    private var clock = Date(timeIntervalSince1970: 1_800_000_000)

    override func tearDown() {
        for suite in suites {
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        }
        suites = []
        super.tearDown()
    }

    private func makeDefaults(_ name: String) -> UserDefaults {
        let suite = "LoginInformationControllerTests.\(name)"
        suites.append(suite)
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    private func makeController(_ defaults: UserDefaults, cloud: KeyValueSyncStore? = nil,
                                passwords: PasswordStore = MemoryPasswordStore(),
                                legacy: PasswordStore? = nil) -> LoginInformationController {
        LoginInformationController(defaults: defaults, cloud: cloud, passwords: passwords,
                                   legacyPasswords: legacy) { [unowned self] in self.clock }
    }

    private func tick() {
        clock = clock.addingTimeInterval(60)
    }

    private let pickled = "pickled.netrek.org"

    // MARK: - Choosing

    func testFreshDevice_AsksFirst() {
        let controller = makeController(makeDefaults("fresh"))
        XCTAssertEqual(controller.playerName, "")
        XCTAssertEqual(controller.plan(for: pickled), .ask(.firstTime))
        // Nothing waits on the question: a login now is guest.
        XCTAssertEqual(controller.login(for: pickled), .guest)
    }

    func testChoosingAName_MakesAPassword() throws {
        let passwords = MemoryPasswordStore()
        let controller = makeController(makeDefaults("choose"), passwords: passwords)
        controller.choose(name: " Spock ")

        XCTAssertEqual(controller.playerName, "Spock")
        let password = try XCTUnwrap(passwords.password(for: "Spock"))
        XCTAssertEqual(password.count, NetrekPassword.length)
        XCTAssertEqual(controller.login(for: pickled), .named(name: "Spock", password: password))
    }

    func testChoosingTheSameNameAgain_KeepsItsPassword() {
        let passwords = MemoryPasswordStore()
        let controller = makeController(makeDefaults("again"), passwords: passwords)
        controller.choose(name: "Spock")
        let first = passwords.password(for: "Spock")
        controller.playAsGuest()
        controller.choose(name: "Spock")
        XCTAssertEqual(passwords.password(for: "Spock"), first)
    }

    func testVeteranPassword_IsKept() {
        let passwords = MemoryPasswordStore()
        let controller = makeController(makeDefaults("veteran"), passwords: passwords)
        controller.choose(name: "Spock", password: "old pass")
        XCTAssertEqual(controller.login(for: pickled), .named(name: "Spock", password: "old pass"))
    }

    func testPlayAsGuest_KeepsThePassword() {
        let passwords = MemoryPasswordStore()
        let controller = makeController(makeDefaults("guest"), passwords: passwords)
        controller.choose(name: "Spock")
        controller.playAsGuest()
        XCTAssertEqual(controller.playerName, "")
        XCTAssertEqual(controller.plan(for: pickled), .login(.guest))
        XCTAssertNotNil(passwords.password(for: "Spock"))
    }

    func testFirstTimeGuest_IsAskedOnlyOnce() {
        let defaults = makeDefaults("once")
        let controller = makeController(defaults)
        controller.apply(.guest, to: .firstTime, host: pickled)
        XCTAssertEqual(controller.plan(for: pickled), .login(.guest))
        // And after a relaunch.
        XCTAssertEqual(makeController(defaults).plan(for: pickled), .login(.guest))
    }

    func testCancel_AsksAgainNextTime() {
        let controller = makeController(makeDefaults("cancel"))
        controller.apply(.cancelled, to: .firstTime, host: pickled)
        XCTAssertEqual(controller.plan(for: pickled), .ask(.firstTime))
    }

    // MARK: - Taken names

    func testTakenName_GuestOnThatServerOnly() {
        let controller = makeController(makeDefaults("taken"))
        controller.choose(name: "Spock")
        controller.markTaken("Spock", on: pickled)
        XCTAssertEqual(controller.plan(for: pickled), .login(.guest))
        XCTAssertNotEqual(controller.plan(for: "continuum.us.netrek.org"), .login(.guest))
    }

    func testTypingThePassword_ClearsTheTakenMark() {
        let controller = makeController(makeDefaults("retry"))
        controller.choose(name: "Spock")
        controller.markTaken("Spock", on: pickled)
        controller.choose(name: "Spock", password: "right one")
        controller.apply(.named("Spock"), to: .nameTaken(name: "Spock"), host: pickled)
        XCTAssertEqual(controller.plan(for: pickled), .login(.named(name: "Spock", password: "right one")))
    }

    // MARK: - iCloud

    func testName_ReachesTheOtherDevice() {
        let cloud = FakeCloud()
        let sharedKeychain = MemoryPasswordStore()
        let mac = makeController(makeDefaults("mac"), cloud: cloud, passwords: sharedKeychain)
        mac.choose(name: "Spock")

        let iPad = makeController(makeDefaults("ipad"), cloud: cloud, passwords: sharedKeychain)
        XCTAssertEqual(iPad.playerName, "Spock")
        XCTAssertEqual(iPad.login(for: pickled), mac.login(for: pickled))
    }

    func testAppleTV_AsksOnceForThePassword() {
        let cloud = FakeCloud()
        let mac = makeController(makeDefaults("mac"), cloud: cloud)
        mac.choose(name: "Spock")

        // Apple TV gets the name but not iCloud Keychain.
        let tv = makeController(makeDefaults("tv"), cloud: cloud, passwords: MemoryPasswordStore())
        XCTAssertEqual(tv.plan(for: pickled), .ask(.needsPassword(name: "Spock")))
        tv.apply(.guest, to: .needsPassword(name: "Spock"), host: pickled)
        XCTAssertEqual(tv.plan(for: pickled), .login(.guest))
        // The other devices keep the name.
        XCTAssertEqual(mac.playerName, "Spock")
    }

    func testNewestChoice_Wins() {
        let cloud = FakeCloud()
        let mac = makeController(makeDefaults("mac"), cloud: cloud)
        let iPad = makeController(makeDefaults("ipad"), cloud: cloud)
        mac.choose(name: "Spock")
        tick()
        iPad.choose(name: "Kirk")
        mac.handleExternalChange(reason: NSUbiquitousKeyValueStoreServerChange)
        XCTAssertEqual(mac.playerName, "Kirk")

        tick()
        mac.playAsGuest()
        iPad.handleExternalChange(reason: NSUbiquitousKeyValueStoreServerChange)
        XCTAssertEqual(iPad.playerName, "")
    }

    func testOtherAppleAccount_ReplacesTheName() throws {
        let cloud = FakeCloud()
        let mac = makeController(makeDefaults("mac"), cloud: cloud)
        mac.choose(name: "Spock")
        cloud.values[LoginInformationController.identityKey] =
            try JSONEncoder().encode(PlayerIdentity(name: "Uhura", changed: .distantPast))
        mac.handleExternalChange(reason: NSUbiquitousKeyValueStoreAccountChange)
        XCTAssertEqual(mac.playerName, "Uhura")
    }

    func testNoICloud_StillWorks() {
        let defaults = makeDefaults("offline")
        makeController(defaults, cloud: nil).choose(name: "Spock")
        XCTAssertEqual(makeController(defaults, cloud: nil).playerName, "Spock")
    }

    func testFreshDevice_LeavesICloudEmpty() {
        let cloud = FakeCloud()
        _ = makeController(makeDefaults("empty"), cloud: cloud)
        XCTAssertNil(cloud.values[LoginInformationController.identityKey])
    }

    // MARK: - Older builds

    private func oldBuild(_ defaults: UserDefaults, name: String, accountOn: Bool) -> MemoryPasswordStore {
        defaults.set(name, forKey: LoginDefault.loginName.rawValue)
        defaults.set("dave", forKey: LoginDefault.userInfo.rawValue)
        defaults.set(accountOn, forKey: LoginDefault.loginAuthenticated.rawValue)
        return MemoryPasswordStore([LoginInformationController.legacyAccount: "hunter2"])
    }

    func testOldAccount_KeepsWorking() {
        let defaults = makeDefaults("legacy")
        let legacy = oldBuild(defaults, name: "Spock", accountOn: true)
        let passwords = MemoryPasswordStore()
        let controller = makeController(defaults, passwords: passwords, legacy: legacy)

        XCTAssertEqual(controller.login(for: pickled), .named(name: "Spock", password: "hunter2"))
        XCTAssertEqual(passwords.password(for: "Spock"), "hunter2")
        // The old copies are gone, the login field among them.
        XCTAssertNil(legacy.password(for: LoginInformationController.legacyAccount))
        XCTAssertNil(defaults.string(forKey: LoginDefault.loginName.rawValue))
        XCTAssertNil(defaults.string(forKey: LoginDefault.userInfo.rawValue))
    }

    func testOldAccountSetToGuest_StaysGuestButKeepsThePassword() {
        let defaults = makeDefaults("legacy-guest")
        let legacy = oldBuild(defaults, name: "Spock", accountOn: false)
        let passwords = MemoryPasswordStore()
        let controller = makeController(defaults, passwords: passwords, legacy: legacy)

        XCTAssertEqual(controller.plan(for: pickled), .login(.guest))
        controller.choose(name: "Spock")
        XCTAssertEqual(controller.login(for: pickled), .named(name: "Spock", password: "hunter2"))
    }

    func testOldAccount_LosesToANewerNameFromICloud() throws {
        let cloud = FakeCloud()
        cloud.values[LoginInformationController.identityKey] =
            try JSONEncoder().encode(PlayerIdentity(name: "Kirk", changed: clock))
        let defaults = makeDefaults("legacy-cloud")
        let controller = makeController(defaults, cloud: cloud, legacy: oldBuild(defaults, name: "Spock", accountOn: true))
        XCTAssertEqual(controller.playerName, "Kirk")
    }

    func testMigration_RunsOnce() {
        let defaults = makeDefaults("legacy-once")
        let legacy = oldBuild(defaults, name: "Spock", accountOn: true)
        let controller = makeController(defaults, legacy: legacy)
        controller.playAsGuest()
        // Put the old copies back: a relaunch must not bring Spock back.
        _ = oldBuild(defaults, name: "Spock", accountOn: true)
        legacy.setPassword("hunter2", for: LoginInformationController.legacyAccount)
        XCTAssertEqual(makeController(defaults, legacy: legacy).playerName, "")
    }

    // MARK: - Test host

    func testTheAppsController_StaysInMemoryUnderTests() {
        let before = UserDefaults.standard.data(forKey: LoginInformationController.identityKey)
        let controller = LoginInformationController()
        controller.choose(name: "TestHostOnly")
        XCTAssertEqual(UserDefaults.standard.data(forKey: LoginInformationController.identityKey), before)
    }

    // MARK: - The connection manager

    func testPlayOnline_FirstTime_ShowsTheNameScreen() {
        let controller = makeController(makeDefaults("manager"))
        let manager = ServerConnectionManager(loginInformationController: controller)
        let stateManager = GameStateManager()
        manager.gameStateManager = stateManager

        XCTAssertFalse(manager.playOnline(hostname: pickled))
        XCTAssertEqual(manager.namePrompt?.reason, .firstTime)
        XCTAssertEqual(manager.namePrompt?.host, pickled)
        XCTAssertNil(manager.reader, "no connection before the player answers")

        // Closing it starts nothing and asks again next time.
        if let prompt = manager.namePrompt {
            manager.finishNamePrompt(prompt, .cancelled)
        }
        XCTAssertNil(manager.namePrompt)
        XCTAssertNil(manager.reader)
        XCTAssertEqual(controller.plan(for: pickled), .ask(.firstTime))
    }

    func testPlayOnline_NoRoom_AsksNothing() {
        let manager = ServerConnectionManager(loginInformationController: makeController(makeDefaults("room")))
        manager.gameStateManager = GameStateManager()
        manager.hasRoomToPlay = false
        XCTAssertFalse(manager.playOnline(hostname: pickled))
        XCTAssertNil(manager.namePrompt)
    }

    func testChooseName_FromTheServerList_HasNoServer() {
        let manager = ServerConnectionManager(loginInformationController: makeController(makeDefaults("list")))
        manager.gameStateManager = GameStateManager()
        manager.chooseName()
        XCTAssertEqual(manager.namePrompt?.reason, .chosen)
        XCTAssertNil(manager.namePrompt?.host)
    }
}
