//
//  ChatSafetyViews.swift
//  Parallax
//
//  The chat safety screens (SSS-285). The switches and the muted players
//  sit in Preferences on macOS, Settings on iPad and the Settings screen on
//  Apple TV. Players and
//  Chat opens from the online pause menu on every platform: a controller,
//  the keyboard and mouse, or touch reach the same buttons. The Mac's
//  message list and player list, and the iPad's message list, also mute and
//  report from a context menu.
//

import NetrekProtocol
import SwiftUI

struct ChatSettingView: View {
    /// Whether the footnote says where to mute and report. Players and Chat
    /// is that place, so it leaves the sentence out.
    var showsPlayersHint = true

    @ObservedObject private var chatSafety = ChatSafety.shared
    #if DEBUG && os(tvOS)
    @FocusState private var switchFocused: Bool
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Show Chat from Other Players", isOn: $chatSafety.showsPlayerChat)
                #if !os(tvOS)
                // On Apple TV a tint fills the whole focused row and hides its label.
                .tint(BrandColors.cyan)
                #endif
                #if DEBUG && os(tvOS)
                .focused($switchFocused)
                .onAppear {
                    // Screenshots: -focusChatSwitch focuses the switch.
                    if ProcessInfo.processInfo.arguments.contains("-focusChatSwitch") { switchFocused = true }
                }
                #endif
            Text(footnote)
                .font(.footnote)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var footnote: String {
        let base = "Off hides every message other players send. Server messages, such as kills and planets "
            + "taken, still show."
        guard showsPlayersHint else { return base }
        return base + " To mute or report one player, open the menu in an online game and choose Players and Chat."
    }
}

/// The chat settings card in Preferences and Settings: the chat switch,
/// iCloud sync, and the muted players, who can be unmuted here outside a
/// game. A plain list of buttons, so the focus engine reaches each Unmute.
struct ChatSettingsSection: View {
    @ObservedObject private var chatSafety = ChatSafety.shared
    @State private var showsMutedList = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ChatSettingView()

            VStack(alignment: .leading, spacing: 8) {
                Toggle("Sync Chat Settings with iCloud", isOn: $chatSafety.syncsWithICloud)
                    #if !os(tvOS)
                    .tint(BrandColors.cyan)
                    #endif
                Text("Muted players and this chat setting are shared with your other devices "
                     + "signed in to the same Apple Account.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            mutedPlayers
        }
    }

    private var mutedPlayers: some View {
        let list = chatSafety.mutedList
        let guests = chatSafety.guestMutes
        let count = chatSafety.mutedCount
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Muted Players")
                Spacer()
                Text(count == 0 ? "None" : "\(count)")
                    .foregroundColor(.secondary)
            }
            if count > 0 {
                Button(showsMutedList ? "Hide Muted Players" : "Show Muted Players") {
                    showsMutedList.toggle()
                }
            }
            if showsMutedList {
                // Guests first: they go when you leave the server.
                ForEach(guests, id: \.self) { guest in
                    mutedRow(title: guest.title, detail: guest.server) { chatSafety.unmute(guest: guest) }
                }
                ForEach(list, id: \.self) { player in
                    mutedRow(title: player.name, detail: detail(player)) { chatSafety.unmute(player) }
                }
            }
        }
        .onChange(of: count == 0) { _, isEmpty in
            if isEmpty { showsMutedList = false }
        }
    }

    private func detail(_ player: MutedPlayer) -> String {
        if let login = player.login, !login.isEmpty {
            return "\(login) on \(player.server)"
        }
        return player.server
    }

    private func mutedRow(title: String, detail: String, unmute: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .lineLimit(1)
                Text(detail)
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Button("Unmute", action: unmute)
                .accessibilityLabel("Unmute \(title), \(detail)")
        }
    }
}

/// The players on this server, each with Mute and Report, and their recent
/// chat. Shown inside the pause menu card; Back returns to the menu.
struct PlayersAndChatView: View {
    let onBack: () -> Void

    @ObservedObject private var chatSafety = ChatSafety.shared
    // Ticks once a second, so players joining and leaving show up.
    @ObservedObject private var updateCounter = Universe.universe.seconds
    @Environment(\.openURL) private var openURL
    @State private var report: ChatReport?

    #if os(tvOS)
    @FocusState private var backFocused: Bool
    #endif

    private var universe: Universe { Universe.universe }

    private var otherPlayers: [Player] {
        universe.activePlayers.filter { $0.playerId != universe.me }
    }

    private var recentChat: [ChatMessage] {
        Array(chatSafety.visibleMessages.filter { $0.playerName != nil }.suffix(8))
    }

    var body: some View {
        if let report {
            ChatReportDetailsView(report: report) { self.report = nil }
        } else {
            list
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Players and Chat")
                    .font(.title)
                    .fontWeight(.bold)
                Spacer()
                backButton
            }

            Text(explanation)
                .font(.callout)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ChatSettingView(showsPlayersHint: false)

                    section("Players") {
                        if otherPlayers.isEmpty {
                            Text("Nobody else is on this server right now.")
                                .foregroundColor(.secondary)
                        }
                        ForEach(otherPlayers, id: \.playerId) { player in
                            playerRow(player)
                        }
                    }

                    section("Recent chat") {
                        if !chatSafety.showsPlayerChat {
                            Text("Chat from other players is hidden. Turn it on above to see it here.")
                                .foregroundColor(.secondary)
                        } else if recentChat.isEmpty {
                            Text("No chat from other players yet.")
                                .foregroundColor(.secondary)
                        }
                        ForEach(recentChat) { message in
                            chatRow(message)
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            #if os(tvOS)
            .frame(maxHeight: 640)
            #else
            .frame(maxHeight: 460)
            #endif
        }
        #if os(tvOS)
        .frame(maxWidth: 1200)
        .onAppear { backFocused = true }
        .onExitCommand { onBack() }
        #else
        .frame(maxWidth: 620)
        #endif
    }

    private var explanation: String {
        let mute = "Mute hides a player's messages on this server, now and next time. A guest is muted for this game only."
        guard ChatReport.isAvailable else { return mute }
        #if os(tvOS)
        return mute + " Report shows how to tell us about a player."
        #else
        return mute + " Report opens an email to us about a player."
        #endif
    }

    @ViewBuilder private var backButton: some View {
        #if os(tvOS)
        Button("Back") { onBack() }
            .focused($backFocused)
        #else
        Button("Back") { onBack() }
            .keyboardShortcut(.cancelAction)
        #endif
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
                .textCase(.uppercase)
                .foregroundColor(BrandColors.cyan)
            content()
        }
    }

    private func playerRow(_ player: Player) -> some View {
        let who = ChatPlayer(player)
        let muted = chatSafety.isMuted(who)
        let name = who.isGuest ? "Guest" : who.name
        return HStack(spacing: 12) {
            Text(who.label)
                .font(.system(.body, design: .monospaced))
                .foregroundColor(NetrekMath.color(team: player.team))
            Text(name)
                .lineLimit(1)
            if who.isRobot { RobotBadge() }
            if muted {
                // A guest's mute lasts for this game only.
                Text(who.isGuest ? "Muted, this game" : "Muted")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Button(muted ? "Unmute" : "Mute") {
                if muted {
                    chatSafety.unmute(who)
                } else {
                    chatSafety.mute(who)
                }
            }
            .accessibilityLabel(muted ? "Unmute \(name), \(who.label)" : "Mute \(name), \(who.label)")
            if !who.isRobot && ChatReport.isAvailable {
                Button("Report") { send(chatSafety.report(who)) }
                    .accessibilityLabel("Report \(name), \(who.label)")
            }
        }
    }

    private func chatRow(_ message: ChatMessage) -> some View {
        HStack(spacing: 12) {
            Text(message.text.trimmingCharacters(in: .newlines))
                .lineLimit(2)
            Spacer()
            if ChatReport.isAvailable, let report = chatSafety.report(message: message) {
                Button("Report") { send(report) }
                    .accessibilityLabel("Report this message from \(report.playerName)")
            }
        }
    }

    private func send(_ report: ChatReport) {
        report.send(using: openURL) { self.report = $0 }
    }
}

extension ChatReport {
    /// Every Report button goes through here. Apple TV has no mail, so it
    /// shows what to send; elsewhere a Mac or iPad with no mail app set up
    /// refuses the link, and that shows the same screen.
    func send(using openURL: OpenURLAction, fallback: @escaping (ChatReport) -> Void) {
        #if os(tvOS)
        fallback(self)
        #else
        send(open: { url, done in openURL(url, completion: done) }, fallback: fallback)
        #endif
    }
}

/// Where to send a report and what to put in it, for when no email opens.
struct ChatReportDetailsView: View {
    let report: ChatReport
    let onBack: () -> Void

    #if os(tvOS)
    @FocusState private var backFocused: Bool
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Report a Player")
                    .font(.title)
                    .fontWeight(.bold)
                Spacer()
                #if os(tvOS)
                Button("Back") { onBack() }
                    .focused($backFocused)
                #else
                Button("Back") { onBack() }
                    .keyboardShortcut(.cancelAction)
                #endif
            }
            Text(intro)
                .fixedSize(horizontal: false, vertical: true)
            Text(report.address)
                .font(.title2)
                .fontWeight(.semibold)
                .foregroundColor(BrandColors.cyan)
                #if !os(tvOS)
                .textSelection(.enabled)
                #endif
            Text("Put this in your email:")
                .foregroundColor(.secondary)
            Text(report.details)
                .font(.system(.body, design: .monospaced))
                .fixedSize(horizontal: false, vertical: true)
                #if !os(tvOS)
                .textSelection(.enabled)
                #endif
            Text(ChatReportCopy.footer(studioName: StudioConfig.current.studioName))
                .font(.footnote)
                .foregroundColor(.secondary)
        }
        #if os(tvOS)
        .frame(maxWidth: 1200)
        .onAppear { backFocused = true }
        .onExitCommand { onBack() }
        #else
        .frame(maxWidth: 620)
        #endif
    }

    private var intro: String {
        #if os(tvOS)
        "Apple TV can't send email. From your phone or computer, write to:"
        #else
        "Your email didn't open. Write to:"
        #endif
    }
}

/// Mute and Report in a message's context menu, on the Mac (right-click)
/// and iPad (touch and hold). Server messages and your own get none.
struct ChatMessageMenu: ViewModifier {
    let message: ChatMessage

    @ObservedObject private var chatSafety = ChatSafety.shared
    @State private var fallback: ChatReport?

    func body(content: Content) -> some View {
        if let player = message.player, message.server != ChatSafety.localServer {
            content.contextMenu {
                ChatPlayerMenuItems(player: player, report: chatSafety.report(message: message)) { fallback = $0 }
            }
            .chatReportFallback($fallback)
        } else {
            content
        }
    }
}

/// The Mute or Unmute and Report items for one player.
struct ChatPlayerMenuItems: View {
    let player: ChatPlayer
    /// A report on one message; nil reports the player's recent chat.
    var report: ChatReport?
    /// Called with the report when no mail app opens, to show the details.
    let onFallback: (ChatReport) -> Void

    @ObservedObject private var chatSafety = ChatSafety.shared
    @Environment(\.openURL) private var openURL

    private var name: String { player.isGuest ? "Guest (\(player.label))" : player.name }

    var body: some View {
        if chatSafety.isMuted(player) {
            Button("Unmute \(name)") { chatSafety.unmute(player) }
        } else {
            Button(player.isGuest ? "Mute \(name) for This Game" : "Mute \(name)") { chatSafety.mute(player) }
        }
        if !player.isRobot && ChatReport.isAvailable {
            Button("Report \(name)") {
                (report ?? chatSafety.report(player)).send(using: openURL, fallback: onFallback)
            }
        }
    }
}

/// Shows the report details in a sheet when a context-menu Report found no
/// mail app. It is the same screen the pause menu shows.
extension View {
    func chatReportFallback(_ report: Binding<ChatReport?>) -> some View {
        sheet(isPresented: Binding(get: { report.wrappedValue != nil },
                                   set: { if !$0 { report.wrappedValue = nil } })) {
            if let shown = report.wrappedValue {
                ChatReportDetailsView(report: shown) { report.wrappedValue = nil }
                    .padding(24)
            }
        }
    }
}

extension View {
    func chatMessageMenu(_ message: ChatMessage) -> some View {
        modifier(ChatMessageMenu(message: message))
    }
}

/// Who reads a chat report (SSS-401): the studio's team when its config names the studio, else said plainly.
enum ChatReportCopy {
    static func footer(studioName: String) -> String {
        studioName.isEmpty ? "Reports go to the people who run this build of the app." : "Reports go to the \(studioName) team."
    }
}
