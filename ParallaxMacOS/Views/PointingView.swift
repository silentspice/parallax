//
//  PointingView.swift
//  Parallax
//
//  Created by Darrell Root on 5/7/20.
//  Copyright © 2020 Darrell Root. All rights reserved.
//
// Code in this file based don https://swiftui-lab.com/a-powerful-combo/

import Foundation
import SwiftUI

extension View {
    /// `takesKeysAfterChat`: the map that takes the keys when Escape leaves
    /// the Messages window's field and the pointer is over no map (the
    /// tactical map).
    func pointingMouse(takesKeysAfterChat: Bool = false, onPoint: @escaping (NSEvent,NSPoint) -> Void) -> some View {
        PointingAreaView(takesKeysAfterChat: takesKeysAfterChat, onPoint: onPoint) { self }
    }
}

struct PointingAreaView<Content>: View where Content : View {
    let takesKeysAfterChat: Bool
    let onPoint: (NSEvent,NSPoint) -> Void
    let content: () -> Content
    
    init(takesKeysAfterChat: Bool, onPoint: @escaping (NSEvent, NSPoint) -> Void, @ViewBuilder content: @escaping () -> Content) {
        self.takesKeysAfterChat = takesKeysAfterChat
        self.onPoint = onPoint
        self.content = content
    }
    var body: some View {
        PointingAreaRepresentable(takesKeysAfterChat: takesKeysAfterChat, onPoint: onPoint, content: self.content())
    }
}
struct PointingAreaRepresentable<Content>: NSViewRepresentable where Content: View {
    let takesKeysAfterChat: Bool
    let onPoint: (NSEvent,NSPoint) -> Void
    let content: Content
    
    func makeNSView(context: Context) -> NSHostingView<Content> {
        let view = PointingNSHostingView(onPoint: onPoint, rootView: self.content)
        view.takesKeysAfterChat = takesKeysAfterChat
        return view
    }
    
    func updateNSView(_ nsView: NSHostingView<Content>, context: Context) {
    }
}

/// A map that flies the ship from the keyboard.
protocol GameKeysResponder: AnyObject {}

class PointingNSHostingView<Content>: NSHostingView<Content>, GameKeysResponder where Content : View {
    let onPoint: (NSEvent,NSPoint) -> Void
    var takesKeysAfterChat = false
    private var chatDoneObserver: NSObjectProtocol?

    static var escapeKeyCode: UInt16 { 53 }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        return true
    }
    // AppKit sends keystrokes only to the first responder, so the map
    // takes that role when it appears and takes it back when clicked.
    override var acceptsFirstResponder: Bool {
        return true
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
    }
    // Keys go to the map under the pointer, as in classic Netrek, so the
    // tactical and strategic maps each take focus when the pointer enters.
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self {
            removeTrackingArea(area)
        }
        addTrackingArea(NSTrackingArea(rect: .zero,
                                       options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }
    override func mouseEntered(with event: NSEvent) {
        // Never pull focus from a message being typed.
        if window?.firstResponder is NSText || window?.firstResponder is NSTextField {
            return
        }
        window?.makeFirstResponder(self)
    }
    init(onPoint: @escaping (NSEvent, NSPoint) -> Void, rootView: Content) {
        self.onPoint = onPoint
        
        super.init(rootView: rootView)
        chatDoneObserver = NotificationCenter.default.addObserver(
            forName: .messageFieldDone, object: nil, queue: nil) { [weak self] note in
            MainActor.assumeIsolated { self?.messageFieldDone(in: note.object as? NSWindow) }
        }
    }

    deinit {
        if let chatDoneObserver { NotificationCenter.default.removeObserver(chatDoneObserver) }
    }

    /// Escape left the message field (SSS-345): the keys come back to the
    /// map under the pointer; else, in the field's own window, to a map
    /// there; else, from the Messages window, to the tactical map.
    private func messageFieldDone(in fieldWindow: NSWindow?) {
        guard let window else { return }
        if window.isVisible, visibleRect.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil)) {
            takeKeys()
        } else if fieldWindow === window {
            if !(window.firstResponder is GameKeysResponder) { takeKeys() }
        } else if takesKeysAfterChat {
            // After the other maps had their say.
            DispatchQueue.main.async { [weak self] in
                guard let self, let window = self.window, window.isVisible,
                      !(NSApp.keyWindow?.firstResponder is GameKeysResponder) else { return }
                self.takeKeys()
            }
        }
    }

    private func takeKeys() {
        guard let window else { return }
        if window.isVisible, !window.isKeyWindow { window.makeKeyAndOrderFront(nil) }
        window.makeFirstResponder(self)
    }
    
    required init(rootView: Content) {
        fatalError("init(rootView:) has not been implemented")
    }
    
    @objc required dynamic init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func keyDown(with event: NSEvent) {
        // Escape opens the pause menu (or closes it), whatever the keymap
        // says; with the refit picker open it cancels the picker, Return
        // changes ship, the arrows pick (SSS-288) and s d c b a o change
        // straight to that ship (SSS-344).
        let refit = RefitController.shared
        let key = RefitMapKey.action(keyCode: event.keyCode, characters: event.charactersIgnoringModifiers,
                                     pickerOpen: refit.isOpen)
        if key == .pauseMenu {
            NotificationCenter.default.post(name: .pauseMenuRequested, object: nil)
            return
        }
        if refit.press(key) { return }
        // A key event carries no pointer position, but keys like t and k
        // aim at the pointer, so read where it is now.
        let pointer = window?.mouseLocationOutsideOfEventStream ?? event.locationInWindow
        self.onPoint(event, self.convert(pointer, from: nil))
    }
    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        self.onPoint(event, self.convert(event.locationInWindow, from: nil))
        //print("left mouse \(NSEvent.mouseLocation)")
    }
    override func rightMouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        self.onPoint(event, self.convert(event.locationInWindow, from: nil))
        //print("right mouse \(NSEvent.mouseLocation)")
    }
    override func mouseDragged(with event: NSEvent) {
        self.onPoint(event, self.convert(event.locationInWindow, from: nil))
        //print("right mouse \(NSEvent.mouseLocation)"
    }
    override func otherMouseDown(with event: NSEvent) {
        self.onPoint(event, self.convert(event.locationInWindow, from: nil))
        //print("right mouse \(NSEvent.mouseLocation)")
    }

}
