//
//  PlayerNameView.swift
//  Parallax
//
//  The name screen (SSS-286): the first Play Online asks for a name other
//  players will see, with Play as Guest as the equal other choice. It also
//  opens when a server says the name belongs to someone else, when a name
//  came from another device without its password (Apple TV), and from
//  Settings and the "Playing as guest · Choose a name" line.
//
//  Keyboard on the Mac (Return chooses, Escape cancels), touch on iPad and
//  focus on Apple TV, where the text fields open the system keyboard.
//

import SwiftUI

enum PlayerNameText {
    #if os(macOS)
    static let settingsPlace = "Login Information in the Game menu"
    #else
    static let settingsPlace = "Settings"
    #endif

    #if os(tvOS)
    static let kept = "Parallax makes a strong password for it and keeps it on this Apple TV, so you never type one."
    #else
    static let kept = "Parallax makes a strong password for it and keeps it in your iCloud Keychain, "
        + "so you never type one and the name works on your other devices."
    #endif

    static func title(for reason: NamePromptReason) -> String {
        switch reason {
        case .firstTime, .chosen: return "Pick a name other players will see"
        case .needsPassword: return "Use your name on this device"
        case .nameTaken: return "That name is taken here"
        }
    }

    static func message(for reason: NamePromptReason) -> String {
        switch reason {
        case .firstTime:
            return "On Netrek servers your name is your character. \(kept) You can change it later in \(settingsPlace)."
        case .chosen:
            return "On Netrek servers your name is your character. \(kept)"
        case .needsPassword(let name):
            return "\(name) came from your other devices. Enter its password to use it here; "
                + "Settings on your Mac or iPad shows it. Or pick another name."
        case .nameTaken:
            return "That name belongs to another player on this server. Pick another name or enter its password."
        }
    }
}

struct PlayerNameView: View {
    let reason: NamePromptReason
    @ObservedObject var controller: LoginInformationController
    let onFinish: (NamePromptOutcome) -> Void

    @State private var name: String
    @State private var password = ""
    @State private var showsPassword: Bool
    @State private var problem: String?
    @FocusState private var nameFocused: Bool

    init(reason: NamePromptReason, controller: LoginInformationController,
         onFinish: @escaping (NamePromptOutcome) -> Void) {
        self.reason = reason
        self.controller = controller
        self.onFinish = onFinish
        switch reason {
        case .needsPassword(let name), .nameTaken(let name):
            _name = State(initialValue: name)
            _showsPassword = State(initialValue: true)
        case .firstTime, .chosen:
            _name = State(initialValue: controller.playerName)
            _showsPassword = State(initialValue: false)
        }
    }

    /// The name the screen opened with, which needs its own password.
    private var knownName: String? {
        switch reason {
        case .needsPassword(let name), .nameTaken(let name): return name
        case .firstTime, .chosen: return nil
        }
    }

    /// From Settings the other choice is Cancel; on the way into a game it is guest.
    private var offersGuest: Bool { reason != .chosen }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(PlayerNameText.title(for: reason))
                    .font(.title2)
                    .fontWeight(.bold)
                    .fixedSize(horizontal: false, vertical: true)
                Text(PlayerNameText.message(for: reason))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                TextField("Name", text: $name)
                    .focused($nameFocused)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    #if !os(tvOS)
                    .textFieldStyle(.roundedBorder)
                    #endif
                    .onSubmit(choose)
                    .onChange(of: name) { _, _ in problem = nil }
                Text("Up to \(PlayerNameRule.maxLength) letters, digits, spaces and simple punctuation.")
                    .font(.footnote)
                    .foregroundColor(.secondary)

                if showsPassword {
                    SecureField("Password", text: $password)
                        #if !os(tvOS)
                        .textFieldStyle(.roundedBorder)
                        #endif
                        .onSubmit(choose)
                        .onChange(of: password) { _, _ in problem = nil }
                    Text("Netrek sends passwords unencrypted, so use one you use nowhere else.")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Button("I already have a Netrek character") { showsPassword = true }
                        #if os(macOS)
                        .buttonStyle(.link)
                        #endif
                }

                if let problem {
                    Text(problem)
                        .foregroundColor(.yellow)
                        .fixedSize(horizontal: false, vertical: true)
                }

                choices
                    .padding(.top, 6)
            }
            .padding(30)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            #if !os(tvOS)
            // Apple TV leaves focus where the system puts it; selecting the
            // field opens the keyboard.
            nameFocused = true
            #endif
        }
    }

    /// The two choices, the same size and weight. Side by side, or one
    /// above the other when there isn't room.
    private var choices: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { chooseButton; otherButton }
            VStack(spacing: 12) { chooseButton; otherButton }
        }
    }

    private var chooseButton: some View {
        Button(action: choose) {
            Text(knownName == nil ? "Choose a Name" : "Use This Name")
                .frame(maxWidth: .infinity)
        }
        #if !os(tvOS)
        .buttonStyle(.borderedProminent)
        .keyboardShortcut(.defaultAction)
        #endif
    }

    @ViewBuilder
    private var otherButton: some View {
        if offersGuest {
            Button { onFinish(.guest) } label: {
                Text("Play as Guest").frame(maxWidth: .infinity)
            }
            #if !os(tvOS)
            .buttonStyle(.borderedProminent)
            #endif
            #if os(macOS)
            // Escape closes without playing, as on any Mac sheet.
            .background {
                Button("Cancel") { onFinish(.cancelled) }
                    .keyboardShortcut(.cancelAction)
                    .opacity(0)
                    .accessibilityHidden(true)
            }
            #endif
        } else {
            Button { onFinish(.cancelled) } label: {
                Text("Cancel").frame(maxWidth: .infinity)
            }
            #if !os(tvOS)
            .buttonStyle(.bordered)
            .keyboardShortcut(.cancelAction)
            #endif
        }
    }

    private func choose() {
        let cleaned = PlayerNameRule.cleaned(name)
        let typed = showsPassword ? password : ""
        if let message = NameScreenRule.problem(name: cleaned, typedPassword: typed, reason: reason,
                                                hasPasswordHere: controller.password(for: cleaned) != nil) {
            problem = message
            return
        }
        controller.choose(name: cleaned, password: typed.isEmpty ? nil : typed)
        onFinish(.named(cleaned))
    }
}

/// The name screen for a prompt from `ServerConnectionManager`.
struct PlayerNamePromptSheet: View {
    let prompt: NamePrompt
    @EnvironmentObject var connectionManager: ServerConnectionManager

    var body: some View {
        PlayerNameView(reason: prompt.reason, controller: connectionManager.loginInformationController) { outcome in
            connectionManager.finishNamePrompt(prompt, outcome)
        }
        #if os(macOS)
        .frame(width: 520, height: 440)
        #endif
        .environment(\.colorScheme, .dark)
        #if !os(tvOS)
        // On Apple TV a tint fills the buttons and hides their labels (SSS-365).
        .tint(BrandColors.cyan)
        #endif
    }
}

/// "Playing as guest · Choose a name", the quiet way back to the name
/// screen after the first time. `onlyAsGuest` hides it once a name is in use.
struct PlayingAsLine: View {
    var onlyAsGuest = false
    @EnvironmentObject var connectionManager: ServerConnectionManager

    var body: some View {
        PlayingAsLineContent(onlyAsGuest: onlyAsGuest,
                             controller: connectionManager.loginInformationController)
    }
}

private struct PlayingAsLineContent: View {
    let onlyAsGuest: Bool
    @ObservedObject var controller: LoginInformationController
    @EnvironmentObject var connectionManager: ServerConnectionManager

    /// In a game, what was sent; on the server list, what will be.
    private var isGuest: Bool {
        if let login = connectionManager.currentLogin, connectionManager.gameStateManager?.gameState == .loginAccepted {
            return login.isGuest
        }
        return controller.playerName.isEmpty
    }

    var body: some View {
        if isGuest {
            Button { connectionManager.chooseName() } label: {
                Text("Playing as guest · ").foregroundColor(.secondary) + Text("Choose a name")
            }
            .font(.callout)
            #if os(macOS)
            .buttonStyle(.link)
            #endif
        } else if !onlyAsGuest {
            Button { connectionManager.chooseName() } label: {
                Text("Playing as \(controller.playerName) · ").foregroundColor(.secondary) + Text("Change")
            }
            .font(.callout)
            #if os(macOS)
            .buttonStyle(.link)
            #endif
        }
    }
}

/// The name in Settings (Login Information on the Mac): change it, play as
/// guest, or show the password to use the name from another client.
struct PlayerNameSettingsSection: View {
    @ObservedObject var controller: LoginInformationController
    @State private var showsPassword = false
    @State private var editing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Netrek Name")
                Spacer()
                Text(controller.playerName.isEmpty ? "Guest" : controller.playerName)
                    .foregroundColor(.secondary)
            }
            Text("The name other players see on public servers. It syncs with your other devices "
                 + "signed in to the same Apple Account.")
                .font(.footnote)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Button(controller.playerName.isEmpty ? "Choose a Name" : "Change Name") { editing = true }

            if !controller.playerName.isEmpty {
                Button(showsPassword ? "Hide Password" : "Show Password") { showsPassword.toggle() }
                if showsPassword {
                    passwordText
                }
                Button("Play as Guest") {
                    showsPassword = false
                    controller.playAsGuest()
                }
            }
        }
        .sheet(isPresented: $editing) {
            PlayerNameView(reason: .chosen, controller: controller) { _ in editing = false }
                #if os(macOS)
                .frame(width: 520, height: 400)
                #endif
                .environment(\.colorScheme, .dark)
                #if !os(tvOS)
                .tint(BrandColors.cyan)   // hides tvOS button labels (SSS-365)
                #endif
        }
    }

    @ViewBuilder
    private var passwordText: some View {
        if let password = controller.password {
            VStack(alignment: .leading, spacing: 6) {
                Text(password)
                    .font(.body.monospaced())
                    #if !os(tvOS)
                    .textSelection(.enabled)
                    #endif
                Text("To use \(controller.playerName) from another Netrek client, log in with this password. "
                     + "Netrek sends it unencrypted, so don't use it anywhere else.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Text("This device doesn't have the password for \(controller.playerName). "
                 + "Choose the name again here and type its password.")
                .font(.footnote)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
