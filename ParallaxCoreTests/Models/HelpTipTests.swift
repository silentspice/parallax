//
//  HelpTipTests.swift
//  ParallaxCoreTests
//
//  The first tip is on screen behind the Play menu (SSS-242), so it must
//  describe the menus the app really has. The Apple TV and iPad get no tip
//  that names keys, and a tip still waiting when the game starts never
//  lands (SSS-309).
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class HelpTipTests: XCTestCase {

    func testFirstTip_PointsToTutorial() {
        XCTAssertTrue(Help.tips[0].contains("Tutorial"))
    }

    func testFirstTip_DoesNotMentionMenusThatNoLongerExist() {
        for tip in [Help.tips[0]] {
            XCTAssertFalse(tip.contains("Select Server"))
            XCTAssertFalse(tip.contains("Launch Ship"))
        }
    }

    // MARK: - No keyboard tips without a keyboard (SSS-309)

    private let keyWords = ["mouse", "Preferences", " hit ", "Hit ", "Hitting ", "use z ", "T activates",
                            "l locks", "window", "launch ship", " key"]

    private func assertNoKeyWords(_ tips: [String], _ device: String, file: StaticString = #filePath, line: UInt = #line) {
        for tip in tips {
            for word in keyWords {
                XCTAssertFalse(tip.contains(word), "\(device): \"\(tip)\" names \"\(word)\"", file: file, line: line)
            }
        }
    }

    func testAppleTV_GetsNoKeyboardTips_EvenWithAKeyboard() {
        // The first tip is checked too: each device has its own.
        assertNoKeyWords(Help.tipList(on: .tv, keyboardConnected: false), "Apple TV")
        assertNoKeyWords(Help.tipList(on: .tv, keyboardConnected: true), "Apple TV with a keyboard")
    }

    func testIPadWithoutAKeyboard_GetsNoKeyboardTips() {
        assertNoKeyWords(Help.tipList(on: .iPad, keyboardConnected: false), "iPad")
    }

    func testIPadWithAKeyboard_GetsTheKeyboardTips() {
        XCTAssertTrue(Help.showsKeyboardTips(on: .iPad, keyboardConnected: true))
        XCTAssertTrue(Help.tipList(on: .iPad, keyboardConnected: true).contains { $0.contains("hit o to enter orbit") })
    }

    func testMac_KeepsEveryTip() {
        let mac = Help.tipList(on: .mac, keyboardConnected: false)
        let tv = Help.tipList(on: .tv, keyboardConnected: false)
        XCTAssertEqual(mac.count, tv.count + Help.keyboardTips.count + Help.macOnlyTips.count)
        XCTAssertTrue(mac.contains { $0.contains("hit o to enter orbit") })
        XCTAssertFalse(tv.contains { $0.contains("hit o to enter orbit") })
    }

    func testFirstTip_ComesFirst_OnEveryDevice() {
        for platform in [TipPlatform.mac, .iPad, .tv] {
            for keyboard in [false, true] {
                XCTAssertEqual(Help.tipList(on: platform, keyboardConnected: keyboard).first,
                               Help.firstTip(on: platform))
            }
        }
    }

    func testTheTestHostIsTheMac() {
        // The tests run on the Mac, so the device rules above are what the
        // Apple TV and iPad builds use: TipPlatform.current is set by #if.
        XCTAssertEqual(TipPlatform.current, .mac)
        XCTAssertEqual(Help.firstTip, Help.firstTip(on: .mac))
    }

    // MARK: - A tip waiting when the game starts (SSS-309)

    /// A Help whose queued tips wait until the test runs them.
    private func helpHoldingTips() -> (Help, () -> Void) {
        let help = Help()
        var waiting: [() -> Void] = []
        help.schedule = { _, work in waiting.append(work) }
        return (help, { let work = waiting; waiting = []; work.forEach { $0() } })
    }

    @MainActor
    func testATipQueuedBeforeTheGameStarts_NeverLands() {
        let (help, runQueued) = helpHoldingTips()
        help.tipCount = 10
        help.nextTip()
        help.noTip()
        runQueued()
        XCTAssertEqual(help.currentTip, "")
    }

    @MainActor
    func testATipWithNothingAfterIt_Lands() {
        let (help, runQueued) = helpHoldingTips()
        help.tipCount = 0
        help.noTip()
        help.nextTip()
        runQueued()
        XCTAssertEqual(help.currentTip, Help.tips[0])
    }

    @MainActor
    func testNoTip_ClearsAtOnce() {
        let help = Help()
        help.noTip()
        XCTAssertEqual(help.currentTip, "")
    }

    // MARK: - Where tips are asked for (SSS-309)

    @MainActor
    func testPlayMenu_GetsATip_EvenIfAMissionDidNotClearItsFlag() {
        let (help, runQueued) = helpHoldingTips()
        help.tipCount = 0
        let gsm = GameStateManager()
        gsm.help = help
        gsm.inTrainingMission = true
        gsm.newGameState(.noServerSelected)
        runQueued()
        XCTAssertEqual(help.currentTip, Help.tips[0])
    }

    @MainActor
    func testAMissionConnecting_ShowsNoTip() {
        let (help, runQueued) = helpHoldingTips()
        help.tipCount = 0
        let gsm = GameStateManager()
        gsm.help = help
        gsm.newGameState(.noServerSelected)
        gsm.inTrainingMission = true
        gsm.newGameState(.serverSelected)
        runQueued()
        XCTAssertEqual(help.currentTip, "")
    }

    // MARK: - Mission sheets on the Mac (SSS-326)

    /// On the Mac the Play menu steps aside for the briefing and results
    /// sheets, which uncovers the game window. Its tip hides there and comes
    /// back when the sheet closes; the tip itself is left alone.
    func testGameWindowTip_HidesBehindTheMissionSheets() {
        XCTAssertFalse(GameScreen.missionBriefing.showsGameWindowTip)
        XCTAssertFalse(GameScreen.missionResults.showsGameWindowTip)
    }

    func testGameWindowTip_ShowsEverywhereElse() {
        for screen in GameScreen.allCases where screen != .missionBriefing && screen != .missionResults {
            XCTAssertTrue(screen.showsGameWindowTip, "\(screen)")
        }
    }

    @MainActor
    func testOpeningABriefing_LeavesTheMenusTip() {
        let (help, runQueued) = helpHoldingTips()
        help.tipCount = 0
        let gsm = GameStateManager()
        gsm.help = help
        gsm.newGameState(.noServerSelected)
        runQueued()
        gsm.gameScreen = .missionBriefing
        gsm.gameScreen = .missionSelect
        gsm.gameScreen = .noServerSelected
        XCTAssertEqual(help.currentTip, Help.tips[0], "Back from a briefing, the Play menu keeps its tip")
    }

    // MARK: - Tips that name the Mac's menus and windows (SSS-326)

    /// The Mac's tips name the menus and windows the app has now.
    func testMacTips_NameTheMenusTheAppHas() {
        let text = Help.tipList(on: .mac, keyboardConnected: false).joined(separator: "\n")
        XCTAssertFalse(text.contains("Netrek -> Preferences"), "Preferences is in the Game menu")
        XCTAssertFalse(text.contains("communications window"), "The window is called Messages")
        XCTAssertTrue(text.contains("Game > Preferences"))
    }

    /// An iPad with a keyboard has no Game menu and no Messages window.
    func testIPadWithAKeyboard_GetsNoMacOnlyTips() {
        let iPad = Help.tipList(on: .iPad, keyboardConnected: true)
        for tip in Help.macOnlyTips {
            XCTAssertFalse(iPad.contains(tip), "iPad shows Mac-only tip \"\(tip)\"")
        }
        XCTAssertFalse(iPad.contains { $0.contains("Preferences") || $0.contains("Messages window") })
    }
}
