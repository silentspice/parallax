//
//  PointingViewFocusTests.swift
//  ParallaxCoreTests
//
//  On macOS the tactical and strategic maps take keystrokes through
//  PointingNSHostingView.keyDown. AppKit only delivers keys to the first
//  responder, so the map has to accept that role, take it when it
//  appears, and take it back when clicked.
//

import AppKit
import SwiftUI
import XCTest
import NetrekProtocol
@testable import Parallax

@MainActor
final class PointingViewFocusTests: XCTestCase {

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

    func testMap_AcceptsKeyboardFocus() {
        XCTAssertTrue(makeMap().acceptsFirstResponder)
    }

    func testMap_TakesKeyboardFocusWhenItAppears() {
        let map = makeMap()
        let window = makeWindow(containing: map)
        XCTAssertTrue(window.firstResponder === map)
    }

    func testMap_TakesKeyboardFocusBackWhenClicked() {
        let map = makeMap()
        let window = makeWindow(containing: map)
        let field = NSTextField(frame: .zero)
        window.contentView!.addSubview(field)
        window.makeFirstResponder(field)
        XCTAssertFalse(window.firstResponder === map)

        let click = NSEvent.mouseEvent(with: .leftMouseDown, location: NSPoint(x: 10, y: 10),
                                       modifierFlags: [], timestamp: 0,
                                       windowNumber: window.windowNumber, context: nil,
                                       eventNumber: 0, clickCount: 1, pressure: 1)!
        map.mouseDown(with: click)
        XCTAssertTrue(window.firstResponder === map)
    }

    func testKeystroke_ReachesTheMap() {
        var received: [NSEvent.EventType] = []
        let map = PointingNSHostingView(onPoint: { event, _ in received.append(event.type) },
                                        rootView: Color.clear)
        let window = makeWindow(containing: map)
        let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                   timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                   characters: "t", charactersIgnoringModifiers: "t",
                                   isARepeat: false, keyCode: 17)!
        window.sendEvent(key)
        XCTAssertEqual(received, [.keyDown])
    }

    // Classic Netrek sends keys to the map under the pointer: the tactical
    // and strategic maps sit side by side, and l locks on whichever one the
    // pointer is over.

    private func enter(_ map: NSView, in window: NSWindow) {
        let event = NSEvent.enterExitEvent(with: .mouseEntered, location: NSPoint(x: 10, y: 10),
                                           modifierFlags: [], timestamp: 0,
                                           windowNumber: window.windowNumber, context: nil,
                                           eventNumber: 0, trackingNumber: 0, userData: nil)!
        map.mouseEntered(with: event)
    }

    func testPointerEnteringTheOtherMap_MovesKeyboardFocusToIt() {
        let tactical = makeMap()
        let window = makeWindow(containing: tactical)
        let strategic = makeMap()
        window.contentView!.addSubview(strategic)
        window.makeFirstResponder(tactical)

        enter(strategic, in: window)
        XCTAssertTrue(window.firstResponder === strategic)
    }

    func testPointerEnteringAMap_DoesNotInterruptTypingAMessage() {
        let map = makeMap()
        let window = makeWindow(containing: map)
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 100, height: 20))
        window.contentView!.addSubview(field)
        window.makeFirstResponder(field)
        let typing = window.firstResponder

        enter(map, in: window)
        XCTAssertTrue(window.firstResponder === typing)
    }
}
