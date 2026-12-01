//
//  MessagesView.swift
//  Parallax
//
//  Created by Darrell Root on 5/9/20.
//  Copyright © 2020 Darrell Root. All rights reserved.
//

import AppKit
import SwiftUI
import NetrekProtocol

struct MessagesView: View {
    @ObservedObject var universe: Universe
    @State var newMessage: String = ""
    /// Who the next message goes to (SSS-347). m then a key picks it.
    @State private var recipient: MessageRecipient = .all
    /// True right after m: the next key picks the recipient, as in COW.
    @State private var awaitingAddress = false
    @State private var addressHint: String?
    /// Which messages show (SSS-353).
    @State private var stream: MessageStream = .everything
    @FocusState var textFieldFocused
    @EnvironmentObject var gameStateManager: GameStateManager
    @EnvironmentObject var connectionManager: ServerConnectionManager
    // What shows: muted players and, with the switch off, all other
    // players' chat are left out (SSS-285).
    @ObservedObject private var chatSafety = ChatSafety.shared
    /// m opens the field, Escape leaves it (SSS-345).
    @Environment(\.keymapController) private var keymapController
    @State private var windowBox = WindowBox()
    @State private var keyMonitor: Any?

    private var myTeam: Team { universe.players[safe: universe.me]?.team ?? .independent }

    var body: some View {
        VStack(alignment: .leading) {
            if gameStateManager.showsChatSendControls {
            HStack {
                recipientMenu
                TextField("New Message", text: $newMessage, onCommit: sendMessage)
                    .focused($textFieldFocused)
            }
            if awaitingAddress {
                Text(addressHint ?? MessageAddressKey.prompt)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            // Real distress calls to your team (SSS-348), as E and F send.
            HStack {
                Button("Call for Help") {
                    keymapController?.execute(.distressHelp, location: nil)
                }
                .help("Tells your team your shields, damage, fuel and armies (E)")
                Button("Report Armies") {
                    keymapController?.execute(.distressCarrying, location: nil)
                }
                .help("Tells your team how many armies you carry (F)")
            }
            }

            Picker("Show", selection: $stream) {
                ForEach(MessageStream.allCases) { stream in
                    Text(stream.title).tag(stream)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            // Scroll back through the stream; the newest line stays in view.
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(chatSafety.visibleMessages(in: stream)) { message in
                            Text(message.text)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .chatMessageMenu(message)
                                .id(message.id)
                        }
                    }
                }
                .onChange(of: chatSafety.log.last?.id) { _, _ in scrollToEnd(reader) }
                .onChange(of: stream) { _, _ in scrollToEnd(reader) }
                .onAppear { scrollToEnd(reader) }
            }
        }.padding(10)
        .background(WindowReader(box: windowBox))
        .onReceive(NotificationCenter.default.publisher(for: .messageFieldRequested)) { _ in
            focusField(awaitingAddress: true)
        }
        .onChange(of: textFieldFocused) { _, focused in
            if !focused { awaitingAddress = false }
        }
        .onAppear(perform: watchKeys)
        .onDisappear {
            if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
            keyMonitor = nil
        }
    }

    /// Who the message goes to, for the mouse: everyone, a team, or a
    /// player in the game.
    private var recipientMenu: some View {
        Menu("To: \(recipient.title(myTeam: myTeam, label: label))") {
            Button("Everyone") { recipient = .all }
            ForEach(MessageRecipient.teams, id: \.self) { team in
                Button(MessageRecipient.team(team).title(myTeam: myTeam, label: label)) { recipient = .team(team) }
            }
            Divider()
            ForEach(otherPlayers, id: \.self) { slot in
                Button(label(slot) ?? "") { recipient = .player(slot) }
            }
        }
        .fixedSize()
    }

    /// Slots of everyone else in the game.
    private var otherPlayers: [Int] {
        universe.players.filter { $0.slotStatus != .free && $0.playerId != universe.me }.map(\.playerId)
    }

    /// "R3 Name" for a slot in the game.
    private func label(_ slot: Int) -> String? {
        guard let player = universe.players[safe: slot], player.slotStatus != .free else { return nil }
        let tag = NetrekMath.slotLabel(team: player.team, slot: slot)
        return player.name.isEmpty ? tag : "\(tag) \(player.name)"
    }

    private func scrollToEnd(_ reader: ScrollViewProxy) {
        if let last = chatSafety.visibleMessages(in: stream).last {
            reader.scrollTo(last.id, anchor: .bottom)
        }
    }

    /// The field takes the keys, in its own window brought to the front.
    /// After m the next key picks the recipient.
    private func focusField(awaitingAddress: Bool = false) {
        guard gameStateManager.showsChatSendControls, let window = windowBox.window else { return }
        self.awaitingAddress = awaitingAddress
        addressHint = nil
        if window.isKeyWindow {
            textFieldFocused = true
        } else {
            window.makeKeyAndOrderFront(nil)
            DispatchQueue.main.async { textFieldFocused = true }
        }
    }

    /// m where no map takes keys (the Messages window) and Escape in the
    /// field, before anything else sees them; right after m, the key that
    /// picks the recipient.
    private func watchKeys() {
        guard keyMonitor == nil else { return }
        let box = windowBox
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let window = box.window, event.window === window else { return event }
            let responder = window.firstResponder
            if awaitingAddress, responder is NSText {
                return pickAddress(event, in: window)
            }
            switch MessageFieldKey.action(keyCode: event.keyCode, characters: event.charactersIgnoringModifiers,
                                          typing: responder is NSText,
                                          gameTakesKeys: responder is GameKeysResponder,
                                          keymap: keymapController?.keymap ?? [:]) {
            case .focusField:
                focusField(awaitingAddress: true)
                return nil
            case .leaveField:
                leaveField(window)
                return nil
            case .pass:
                return event
            }
        }
    }

    private func pickAddress(_ event: NSEvent, in window: NSWindow) -> NSEvent? {
        let players = universe.players
        switch MessageAddressKey.action(keyCode: event.keyCode, characters: event.characters, myTeam: myTeam,
                                        slotInGame: { players[safe: $0].map { $0.slotStatus != .free } ?? false }) {
        case .leave:
            leaveField(window)
        case .keep:
            awaitingAddress = false
        case .pick(let picked):
            recipient = picked
            awaitingAddress = false
        case .notARecipient:
            addressHint = "No one has that letter. " + MessageAddressKey.prompt
        }
        return nil
    }

    private func leaveField(_ window: NSWindow) {
        awaitingAddress = false
        textFieldFocused = false
        NotificationCenter.default.post(name: .messageFieldDone, object: window)
    }
    func sendMessage() {
        let text = newMessage
        guard !text.isEmpty else { return }
        connectionManager.send(content: recipient.packet(message: text))
        // The server sends nothing back for a message to another team or
        // another player, so keep a copy, as COW does.
        if let copy = recipient.copyForMe(text: text, mySlot: universe.me, myTeam: myTeam,
                                          label: { slot in
                                              universe.players[safe: slot].map {
                                                  NetrekMath.slotLabel(team: $0.team, slot: slot)
                                              }
                                          }) {
            chatSafety.noteSent(copy)
        }
        newMessage = ""
    }
}

/// The window a view is in, for AppKit work SwiftUI can't do.
final class WindowBox {
    weak var window: NSWindow?
}

struct WindowReader: NSViewRepresentable {
    let box: WindowBox

    func makeNSView(context: Context) -> NSView {
        let view = WindowReaderView()
        view.box = box
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class WindowReaderView: NSView {
        var box: WindowBox?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            box?.window = window
        }
    }
}

/*struct MessagesView_Previews: PreviewProvider {
    static var previews: some View {
        MessagesView()
    }
}*/
