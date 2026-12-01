//
//  MessageFieldKeysTests.swift
//  ParallaxCoreTests
//
//  m opens the message field and Escape leaves it, as COW's m starts a
//  message (SSS-345). Typing in the field never flies the ship.
//

import AppKit
import SwiftUI
import XCTest
import NetrekProtocol
@testable import Parallax

@MainActor
final class MessageFieldKeysTests: XCTestCase {

    private func defaultKeymap() -> [Control: Command] {
        let controller = KeymapController(defaults: makeScratchDefaults())
        controller.setDefaults()
        return controller.keymap
    }

    // MARK: - The m key

    func testM_WritesAMessage() {
        XCTAssertEqual(defaultKeymap()[.mKey], .message)
    }

    func testMessageCommand_AsksForTheField() {
        let controller = KeymapController(defaults: makeScratchDefaults())
        controller.gameStateProvider = MockGameStateProvider(gameState: .gameActive)
        let asked = expectation(forNotification: .messageFieldRequested, object: nil)
        controller.execute(.mKey, location: nil)
        wait(for: [asked], timeout: 1)
    }

    // MARK: - Keys the message view takes itself

    private func action(_ keyCode: UInt16, _ characters: String, typing: Bool, gameTakesKeys: Bool = false,
                        keymap: [Control: Command]? = nil) -> MessageFieldKey {
        MessageFieldKey.action(keyCode: keyCode, characters: characters, typing: typing,
                               gameTakesKeys: gameTakesKeys, keymap: keymap ?? defaultKeymap())
    }

    func testM_InTheMessagesWindow_OpensTheField() {
        XCTAssertEqual(action(46, "m", typing: false), .focusField)
    }

    func testM_OverTheMap_IsLeftToTheKeymap() {
        // The map takes it and sends .message itself, once.
        XCTAssertEqual(action(46, "m", typing: false, gameTakesKeys: true), .pass)
    }

    func testM_WhileTyping_IsJustALetter() {
        XCTAssertEqual(action(46, "m", typing: true), .pass)
    }

    func testEscape_WhileTyping_LeavesTheField() {
        XCTAssertEqual(action(53, "\u{1b}", typing: true), .leaveField)
    }

    func testEscape_NotTyping_IsLeftAlone() {
        XCTAssertEqual(action(53, "\u{1b}", typing: false), .pass)
    }

    func testOtherKeys_AreLeftAlone() {
        XCTAssertEqual(action(17, "t", typing: false), .pass)
        XCTAssertEqual(action(17, "t", typing: true), .pass)
    }

    func testAMovedMessageKey_IsFollowed() {
        var keymap = defaultKeymap()
        keymap[.mKey] = Command.nothing
        keymap[.MKey] = .message
        XCTAssertEqual(action(46, "m", typing: false, keymap: keymap), .pass)
        XCTAssertEqual(action(46, "M", typing: false, keymap: keymap), .focusField)
    }

    // MARK: - The map takes the keys back

    private func makeMap() -> PointingNSHostingView<Color> {
        PointingNSHostingView(onPoint: { _, _ in }, rootView: Color.clear)
    }

    private func makeWindow(containing view: NSView) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
                              styleMask: [.titled], backing: .buffered, defer: true)
        window.contentView = NSView(frame: window.contentRect(forFrameRect: window.frame))
        view.frame = window.contentView!.bounds
        window.contentView!.addSubview(view)
        return window
    }

    func testLeavingTheField_GivesTheMapTheKeysBack() {
        let map = makeMap()
        let window = makeWindow(containing: map)
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 100, height: 20))
        window.contentView!.addSubview(field)
        window.makeFirstResponder(field)
        XCTAssertFalse(window.firstResponder === map)

        NotificationCenter.default.post(name: .messageFieldDone, object: window)
        XCTAssertTrue(window.firstResponder === map)
    }

    func testLeavingTheField_DoesNotMoveKeysBetweenMaps() {
        let tactical = makeMap()
        let window = makeWindow(containing: tactical)
        let strategic = makeMap()
        window.contentView!.addSubview(strategic)
        window.makeFirstResponder(strategic)

        NotificationCenter.default.post(name: .messageFieldDone, object: window)
        XCTAssertTrue(window.firstResponder === strategic)
    }

    func testHelp_ListsEscapeForTheField() {
        XCTAssertTrue(KeyboardControlsList.gameShortcuts.contains {
            $0.input == "Escape" && $0.action.contains("message")
        })
        let rows = KeyboardControlsList.groups(keymap: defaultKeymap()).flatMap(\.rows)
        XCTAssertEqual(rows.first { $0.action == "Write a message" }?.input, "m")
    }
}
