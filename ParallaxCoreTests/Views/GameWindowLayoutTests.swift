//
//  GameWindowLayoutTests.swift
//  ParallaxCoreTests
//
//  The Mac game window (SSS-291). A player on r/Netrek couldn't make the
//  window tall enough to see the chat: the maps were sized from the width
//  alone, so on a wide screen they ran off the bottom.
//

import XCTest
@testable import Parallax

final class GameWindowLayoutTests: XCTestCase {

    private func layout(_ width: CGFloat, _ height: CGFloat, chat: CGFloat = GameWindowLayout.defaultChatHeight) -> GameWindowLayout {
        GameWindowLayout(window: CGSize(width: width, height: height), requestedChatHeight: chat)
    }

    private func assertFits(_ layout: GameWindowLayout, maps: CGFloat = 2, file: StaticString = #filePath, line: UInt = #line) {
        let used = layout.mapSide + GameWindowLayout.dividerHeight + layout.chatHeight
        XCTAssertEqual(used, layout.window.height, accuracy: 0.001, "height used", file: file, line: line)
        XCTAssertLessThanOrEqual(maps * layout.mapSide, layout.window.width, "maps fit across", file: file, line: line)
    }

    func testWideWindow_MapsShrinkSoTheChatStaysOnScreen() {
        // A 27-inch display, full screen: width / 2 alone would make 1280 point maps in a 1415 point window.
        let wide = layout(2560, 1415)
        XCTAssertEqual(wide.chatHeight, GameWindowLayout.defaultChatHeight, accuracy: 0.001)
        XCTAssertEqual(wide.mapSide, 1415 - 6 - 220, accuracy: 0.001)
        assertFits(wide)
    }

    func testTallWindow_ChatGetsTheHeightTheMapsCannotUse() {
        let tall = layout(1200, 1100)
        XCTAssertEqual(tall.mapSide, 600, accuracy: 0.001)
        XCTAssertEqual(tall.chatHeight, 1100 - 6 - 600, accuracy: 0.001)
        assertFits(tall)
    }

    func testSmallestWindow_FitsExactly() {
        let size = GameWindowLayout.minimumWindowSize()
        let smallest = layout(size.width, size.height)
        XCTAssertEqual(smallest.mapSide, GameWindowLayout.minimumMapSide, accuracy: 0.001)
        XCTAssertEqual(smallest.chatHeight, GameWindowLayout.minimumChatHeight, accuracy: 0.001)
        assertFits(smallest)
    }

    func testMoreChat_MeansSmallerMaps() {
        XCTAssertLessThan(layout(2560, 1415, chat: 500).mapSide, layout(2560, 1415).mapSide)
        assertFits(layout(2560, 1415, chat: 500))
    }

    func testDraggedChatHeight_StaysWhereBothStillFit() {
        let window = layout(1600, 1000)
        XCTAssertEqual(window.clampedChatHeight(10), GameWindowLayout.minimumChatHeight)
        XCTAssertEqual(window.clampedChatHeight(900), 1000 - 6 - GameWindowLayout.minimumMapSide)
        XCTAssertEqual(window.clampedChatHeight(300), 300)
    }

    func testGalacticMapInItsOwnWindow_TacticalMapGetsTheWidth() {
        // Width no longer limits a lone map, so the height decides.
        let one = GameWindowLayout(window: CGSize(width: 1200, height: 1000),
                                   requestedChatHeight: GameWindowLayout.defaultChatHeight, maps: 1)
        XCTAssertEqual(one.mapSide, 1000 - 6 - 220, accuracy: 0.001)
        XCTAssertGreaterThan(one.mapSide, layout(1200, 1000).mapSide)
        assertFits(one, maps: 1)
    }

    func testChatInItsOwnWindow_MapsTakeTheFullHeight() {
        let noChat = GameWindowLayout(window: CGSize(width: 2560, height: 1415),
                                      requestedChatHeight: GameWindowLayout.defaultChatHeight, chat: false)
        XCTAssertEqual(noChat.mapSide, 1280 - 0, accuracy: 0.001)
        XCTAssertEqual(noChat.chatHeight, 0)
        XCTAssertGreaterThan(noChat.mapSide, layout(2560, 1415).mapSide)
    }

    func testBothInTheirOwnWindows_TacticalAloneFillsTheHeight() {
        let alone = GameWindowLayout(window: CGSize(width: 1600, height: 900),
                                     requestedChatHeight: GameWindowLayout.defaultChatHeight, maps: 1, chat: false)
        XCTAssertEqual(alone.mapSide, 900, accuracy: 0.001)
    }

    func testSmallestWindow_ShrinksWithWhatItHolds() {
        XCTAssertEqual(GameWindowLayout.minimumWindowSize(), CGSize(width: 1000, height: 666))
        XCTAssertEqual(GameWindowLayout.minimumWindowSize(maps: 1, chat: true), CGSize(width: 1000, height: 666))
        XCTAssertEqual(GameWindowLayout.minimumWindowSize(maps: 2, chat: false), CGSize(width: 1000, height: 666))
        // Never smaller than the Play menu card.
        XCTAssertEqual(GameWindowLayout.minimumWindowSize(maps: 1, chat: false), CGSize(width: 800, height: 666))
    }

    func testTacticalMap_TakesTheRestOfTheRow() {
        // 2560 x 1415: the galactic map is 1189 square, the tactical map the other 1371 across.
        let wide = layout(2560, 1415)
        XCTAssertEqual(wide.tacticalSize.width, 2560 - 1189, accuracy: 0.001)
        XCTAssertEqual(wide.tacticalSize.height, 1189, accuracy: 0.001)
        // On its own it fills the whole game window.
        let alone = GameWindowLayout(window: CGSize(width: 1600, height: 900),
                                     requestedChatHeight: GameWindowLayout.defaultChatHeight, maps: 1, chat: false)
        XCTAssertEqual(alone.tacticalSize, CGSize(width: 1600, height: 900))
    }

    func testWideTacticalMap_KeepsTheClassicScaleOnItsShortSide() {
        XCTAssertEqual(GameWindowLayout.tacticalVisualWidth(for: CGSize(width: 800, height: 800)), 3000, accuracy: 0.001)
        // 16:9 shows 3000 down and more across, at the same points per unit.
        XCTAssertEqual(GameWindowLayout.tacticalVisualWidth(for: CGSize(width: 1600, height: 900)), 3000 * 16 / 9, accuracy: 0.001)
        // Taller than wide: 3000 across, more up and down.
        XCTAssertEqual(GameWindowLayout.tacticalVisualWidth(for: CGSize(width: 600, height: 900)), 3000, accuracy: 0.001)
        XCTAssertEqual(GameWindowLayout.tacticalVisualWidth(for: .zero), 3000)
    }

    func testRequestedChatBelowTheMinimum_IsRaisedToIt() {
        XCTAssertEqual(layout(2560, 1415, chat: 20).chatHeight, GameWindowLayout.minimumChatHeight, accuracy: 0.001)
    }
}
