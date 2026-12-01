//
//  LoginInformationController.swift
//  Parallax
//
//  Created by Darrell Root on 3/14/19.
//  Copyright © 2019 Network Mom LLC. All rights reserved.
//
//  The player's Netrek name and its password (SSS-286), used by all three
//  apps. The name syncs through iCloud's key-value store, as the chat
//  settings do (ChatSettingsSync), and the password through iCloud
//  Keychain, so one player is the same character on every device. Apple TV
//  gets the name but never the password (tvOS doesn't sync Keychain
//  items), so it asks for it once.
//
//  UserDefaults keeps the local copy, so the name works with iCloud off.
//  Builds before SSS-286 kept a name, a password in this device's Keychain
//  and a "Specify Netrek Server Account" switch; the first launch moves
//  them over.
//

import Foundation

@MainActor
final class LoginInformationController: ObservableObject {
    /// The key in UserDefaults and in iCloud.
    static let identityKey = "playerIdentity"
    static let askedKey = "playerNameAsked"
    static let passwordAskedKey = "playerPasswordAskedNames"
    static let takenKey = "playerNameTakenHosts"
    static let migratedKey = "playerNameMigrated"
    /// Keychain items, one per name.
    static let passwordService = StudioConfig.current.keychainService
    /// Where builds before SSS-286 kept the password.
    static let legacyService = "NetrekService"
    static let legacyAccount = "NetrekAccount"

    /// The name other players see, or empty to play as guest.
    @Published private(set) var playerName: String
    /// The first-time question was answered on this device.
    @Published private(set) var askedForName: Bool

    private var identity: PlayerIdentity
    private var passwordAsked: Set<String>
    private var taken: TakenNames

    private let defaults: UserDefaults
    private let cloud: KeyValueSyncStore?
    private let passwords: PasswordStore
    private let now: () -> Date
    private var observer: NSObjectProtocol?

    /// Tests pass their own stores. `legacyPasswords` is where the old
    /// builds kept the password (account `legacyAccount`).
    init(defaults: UserDefaults, cloud: KeyValueSyncStore?, passwords: PasswordStore,
         legacyPasswords: PasswordStore? = nil, now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.cloud = cloud
        self.passwords = passwords
        self.now = now
        identity = Self.decode(defaults.data(forKey: Self.identityKey)) ?? .none
        askedForName = defaults.bool(forKey: Self.askedKey)
        passwordAsked = Set(defaults.stringArray(forKey: Self.passwordAskedKey) ?? [])
        taken = (defaults.data(forKey: Self.takenKey)).flatMap { try? JSONDecoder().decode(TakenNames.self, from: $0) }
            ?? TakenNames()
        playerName = identity.name

        if !defaults.bool(forKey: Self.migratedKey) {
            migrateLegacyLogin(legacyPasswords)
        }

        if let store = cloud as? NSUbiquitousKeyValueStore {
            observer = NotificationCenter.default.addObserver(
                forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                object: store,
                queue: .main
            ) { [weak self] note in
                let reason = note.userInfo?[NSUbiquitousKeyValueStoreChangeReasonKey] as? Int
                MainActor.assumeIsolated {
                    self?.handleExternalChange(reason: reason ?? NSUbiquitousKeyValueStoreServerChange)
                }
            }
        }
        cloud?.synchronize()
        pullFromCloud()
    }

    /// The apps' controller: iCloud and the Keychain. The test host app
    /// keeps everything in memory, so a test run never touches the
    /// developer's real name or password (SSS-217).
    convenience init() {
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            let suite = "parallax.test-host-login"
            UserDefaults().removePersistentDomain(forName: suite)
            self.init(defaults: UserDefaults(suiteName: suite) ?? .standard, cloud: nil,
                      passwords: MemoryPasswordStore())
            return
        }
        #if os(tvOS)
        let synchronizable = false   // tvOS never syncs Keychain items
        #else
        let synchronizable = true
        #endif
        // The old item: this device only, and on the Mac the login keychain.
        let legacy = KeychainPasswordStore(service: Self.legacyService, synchronizable: false, dataProtection: false)
        self.init(defaults: .standard, cloud: NSUbiquitousKeyValueStore.default,
                  passwords: KeychainPasswordStore(service: Self.passwordService, synchronizable: synchronizable),
                  legacyPasswords: legacy)
    }

    deinit {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    // MARK: - Reading

    /// The password for the current name on this device, if any.
    var password: String? {
        playerName.isEmpty ? nil : passwords.password(for: playerName)
    }

    func password(for name: String) -> String? {
        passwords.password(for: name)
    }

    func facts(for host: String) -> PlayerNameFacts {
        PlayerNameFacts(name: playerName,
                        password: password,
                        askedForName: askedForName,
                        askedForPassword: passwordAsked.contains(playerName),
                        takenOnThisServer: !playerName.isEmpty && taken.isTaken(playerName, on: host))
    }

    func plan(for host: String) -> OnlineLoginPlan {
        OnlineLoginPlanner.plan(facts(for: host))
    }

    /// The login to send to this server. A question still open plays as
    /// guest: nothing waits on it.
    func login(for host: String) -> OnlineLogin {
        if case .login(let login) = plan(for: host) { return login }
        return .guest
    }

    // MARK: - Changes

    /// Use this name. A typed password is kept; otherwise the one this
    /// device already has for the name, so picking it again never locks a
    /// player out; otherwise a new one.
    func choose(name: String, password typed: String? = nil) {
        let name = PlayerNameRule.cleaned(name)
        guard !name.isEmpty else { return }
        if let typed, !typed.isEmpty {
            passwords.setPassword(typed, for: name)
        } else if passwords.password(for: name) == nil {
            passwords.setPassword(NetrekPassword.generate(), for: name)
        }
        markAskedForName()
        setIdentity(PlayerIdentity(name: name, changed: now()))
    }

    /// Play as guest on every device. The password stays in the Keychain,
    /// so choosing the name again keeps the character.
    func playAsGuest() {
        markAskedForName()
        setIdentity(PlayerIdentity(name: "", changed: now()))
    }

    /// What the name screen's answer means for this device.
    func apply(_ outcome: NamePromptOutcome, to reason: NamePromptReason, host: String?) {
        switch (outcome, reason) {
        case (.cancelled, _):
            break
        case (.guest, .firstTime):
            markAskedForName()
        case (.guest, .needsPassword(let name)):
            passwordAsked.insert(name)
            defaults.set(Array(passwordAsked).sorted(), forKey: Self.passwordAskedKey)
        case (.guest, _):
            // A taken name is already marked for its server.
            break
        case (.named(let name), _):
            if let host { clearTaken(name, on: host) }
        }
    }

    func markTaken(_ name: String, on host: String) {
        taken.markTaken(name, on: host)
        saveTaken()
    }

    func clearTaken(_ name: String, on host: String) {
        taken.clear(name, on: host)
        saveTaken()
    }

    private func markAskedForName() {
        askedForName = true
        defaults.set(true, forKey: Self.askedKey)
    }

    private func saveTaken() {
        defaults.set(try? JSONEncoder().encode(taken), forKey: Self.takenKey)
    }

    private func setIdentity(_ new: PlayerIdentity) {
        identity = new
        saved()
        cloud?.set(Self.encode(new), forKey: Self.identityKey)
    }

    // MARK: - Older builds

    /// A name set in an older build keeps working: its password moves to
    /// the new Keychain item (synced), and the name to iCloud. A name that
    /// was saved with the switch on Guest moves too, but stays unused.
    private func migrateLegacyLogin(_ legacyPasswords: PasswordStore?) {
        defer { defaults.set(true, forKey: Self.migratedKey) }
        let oldName = PlayerNameRule.cleaned(defaults.string(forKey: LoginDefault.loginName.rawValue) ?? "")
        let wasOn = defaults.bool(forKey: LoginDefault.loginAuthenticated.rawValue)
        guard !oldName.isEmpty, let oldPassword = legacyPasswords?.password(for: Self.legacyAccount),
              !oldPassword.isEmpty else { return }

        passwords.setPassword(oldPassword, for: oldName)
        markAskedForName()
        if wasOn && identity.name.isEmpty {
            // Older than any choice made in this build on another device,
            // so a newer name from iCloud still wins.
            identity = PlayerIdentity(name: oldName, changed: Date(timeIntervalSince1970: 0))
            saved()
        }
        legacyPasswords?.setPassword(nil, for: Self.legacyAccount)
        for key in [LoginDefault.loginName, .userInfo, .loginAuthenticated] {
            defaults.removeObject(forKey: key.rawValue)
        }
    }

    // MARK: - iCloud

    /// Takes the newest name, here or in iCloud, and writes it back if
    /// iCloud hasn't seen it.
    func pullFromCloud() {
        guard let cloud else { return }
        let remote = Self.decode(cloud.data(forKey: Self.identityKey))
        let merged = identity.merged(with: remote)
        if merged != identity {
            identity = merged
            saved()
        }
        // Nothing to share yet: leave iCloud empty.
        if remote != merged && (remote != nil || merged != .none) {
            cloud.set(Self.encode(merged), forKey: Self.identityKey)
        }
    }

    /// For NSUbiquitousKeyValueStore.didChangeExternallyNotification.
    func handleExternalChange(reason: Int) {
        guard let cloud else { return }
        if reason == NSUbiquitousKeyValueStoreAccountChange {
            // Another Apple Account: its name replaces this device's, so
            // one person's character doesn't move into someone else's.
            if let remote = Self.decode(cloud.data(forKey: Self.identityKey)) {
                identity = remote
                saved()
            } else {
                cloud.set(Self.encode(identity), forKey: Self.identityKey)
            }
        } else {
            pullFromCloud()
        }
    }

    // MARK: - Local copy

    private func saved() {
        defaults.set(Self.encode(identity), forKey: Self.identityKey)
        playerName = identity.name
    }

    private static func decode(_ data: Data?) -> PlayerIdentity? {
        guard let data else { return nil }
        return try? JSONDecoder().decode(PlayerIdentity.self, from: data)
    }

    private static func encode(_ identity: PlayerIdentity) -> Data? {
        try? JSONEncoder().encode(identity)
    }
}
