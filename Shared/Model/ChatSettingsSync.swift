//
//  ChatSettingsSync.swift
//  Parallax
//
//  Keeps the chat settings (SSS-285), the mute list and "Show Chat from
//  Other Players", in UserDefaults and, while "Sync Chat Settings with
//  iCloud" is on, in iCloud's key-value store, so every device on one
//  Apple Account shares them. UserDefaults is always the local copy, so
//  the settings work with iCloud off or signed out.
//
//  Merging: each muted or unmuted player keeps the time of its last
//  change, and the newest change wins per player, so an unmute on one
//  device is not undone by an older mute on another. The switch works the
//  same way.
//

import Foundation

/// The part of NSUbiquitousKeyValueStore the chat settings use; tests pass
/// their own.
protocol KeyValueSyncStore: AnyObject {
    func data(forKey key: String) -> Data?
    func set(_ data: Data?, forKey key: String)
    @discardableResult
    func synchronize() -> Bool
}

extension NSUbiquitousKeyValueStore: KeyValueSyncStore {}

/// One player's mute or unmute, and when it happened.
struct MuteEntry: Codable, Equatable {
    let player: MutedPlayer
    var isMuted: Bool
    var changed: Date
}

struct ChatSettingsState: Codable, Equatable {
    /// One entry per player and server, unmuted ones included: an unmute
    /// has to reach the other devices too.
    var mutes: [MuteEntry]
    var showsPlayerChat: Bool
    /// Never changed on this device or any other: the default loses to any choice.
    var showsPlayerChatChanged: Date

    init(mutes: [MuteEntry] = [], showsPlayerChat: Bool = true, showsPlayerChatChanged: Date = .distantPast) {
        self.mutes = mutes
        self.showsPlayerChat = showsPlayerChat
        self.showsPlayerChatChanged = showsPlayerChatChanged
    }

    var mutedPlayers: Set<MutedPlayer> {
        Set(mutes.filter(\.isMuted).map(\.player))
    }

    mutating func setMuted(_ player: MutedPlayer, _ isMuted: Bool, at time: Date) {
        mutes.removeAll { $0.player == player }
        mutes.append(MuteEntry(player: player, isMuted: isMuted, changed: time))
        mutes.sort { ($0.player.server, $0.player.name) < ($1.player.server, $1.player.name) }
    }

    /// The newest change wins, per player and for the switch. On a tie
    /// `other` wins: a pull takes iCloud's copy, so every device ends up
    /// with the same one, and a push keeps the change just made here.
    func merged(with other: ChatSettingsState) -> ChatSettingsState {
        var result = self
        for entry in other.mutes {
            if let mine = result.mutes.first(where: { $0.player == entry.player }) {
                if entry.changed >= mine.changed {
                    result.setMuted(entry.player, entry.isMuted, at: entry.changed)
                }
            } else {
                result.setMuted(entry.player, entry.isMuted, at: entry.changed)
            }
        }
        if other.showsPlayerChatChanged >= showsPlayerChatChanged {
            result.showsPlayerChat = other.showsPlayerChat
            result.showsPlayerChatChanged = other.showsPlayerChatChanged
        }
        return result
    }

    /// Unmutes only matter until every device has seen them. Old ones go
    /// when iCloud runs out of room; mutes always stay.
    mutating func dropUnmutes(olderThan date: Date) {
        mutes.removeAll { !$0.isMuted && $0.changed < date }
    }
}

@MainActor
final class ChatSettingsStore {
    /// The key in UserDefaults and in iCloud.
    static let storageKey = "chatSettings"
    /// "Sync Chat Settings with iCloud", kept on this device only.
    static let syncKey = "syncChatSettingsWithICloud"
    private static let unmuteLifetime: TimeInterval = 365 * 24 * 3600

    private(set) var state: ChatSettingsState
    /// Called after the settings change, here or from another device.
    var onChange: (() -> Void)?

    var syncsWithICloud: Bool {
        didSet {
            guard syncsWithICloud != oldValue else { return }
            defaults.set(syncsWithICloud, forKey: Self.syncKey)
            if syncsWithICloud {
                cloud?.synchronize()
                pullFromCloud()
            }
        }
    }

    private let defaults: UserDefaults
    private let cloud: KeyValueSyncStore?
    private let now: () -> Date
    private var observer: NSObjectProtocol?

    init(defaults: UserDefaults, cloud: KeyValueSyncStore?, now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.cloud = cloud
        self.now = now
        state = Self.decode(defaults.data(forKey: Self.storageKey)) ?? ChatSettingsState()
        syncsWithICloud = defaults.object(forKey: Self.syncKey) as? Bool ?? true

        if let store = cloud as? NSUbiquitousKeyValueStore {
            observer = NotificationCenter.default.addObserver(
                forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                object: store,
                queue: .main
            ) { [weak self] note in
                let reason = note.userInfo?[NSUbiquitousKeyValueStoreChangeReasonKey] as? Int
                let keys = note.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String]
                MainActor.assumeIsolated {
                    self?.handleExternalChange(reason: reason ?? NSUbiquitousKeyValueStoreServerChange,
                                               changedKeys: keys)
                }
            }
        }

        if syncsWithICloud {
            cloud?.synchronize()
            pullFromCloud()
        }
    }

    deinit {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    // MARK: - Changes on this device

    func setMuted(_ player: MutedPlayer, _ isMuted: Bool) {
        state.setMuted(player, isMuted, at: now())
        saved()
        pushToCloud()
    }

    func setShowsPlayerChat(_ shows: Bool) {
        state.showsPlayerChat = shows
        state.showsPlayerChatChanged = now()
        saved()
        pushToCloud()
    }

    // MARK: - iCloud

    /// Merges in what the other devices wrote, and writes back anything
    /// they haven't seen.
    func pullFromCloud() {
        guard syncsWithICloud, let cloud else { return }
        let remote = Self.decode(cloud.data(forKey: Self.storageKey))
        let merged = state.merged(with: remote ?? ChatSettingsState())
        if merged != state {
            state = merged
            saved()
        }
        // Nothing to share yet: leave iCloud empty.
        let worthWriting = remote != nil || merged != ChatSettingsState()
        if remote != merged && worthWriting {
            cloud.set(Self.encode(merged), forKey: Self.storageKey)
        }
    }

    /// For NSUbiquitousKeyValueStore.didChangeExternallyNotification.
    func handleExternalChange(reason: Int, changedKeys: [String]?) {
        guard syncsWithICloud, let cloud else { return }
        switch reason {
        case NSUbiquitousKeyValueStoreAccountChange:
            // Another Apple Account: its settings replace this device's,
            // so one person's mutes don't move into someone else's
            // account. An account with none starts from this device's.
            if let remote = Self.decode(cloud.data(forKey: Self.storageKey)) {
                if remote != state {
                    state = remote
                    saved()
                }
            } else {
                cloud.set(Self.encode(state), forKey: Self.storageKey)
            }
        case NSUbiquitousKeyValueStoreQuotaViolationChange:
            // Over iCloud's limit: drop old unmutes and write the smaller
            // list. The local copy keeps working either way.
            state.dropUnmutes(olderThan: now().addingTimeInterval(-Self.unmuteLifetime))
            saved()
            cloud.set(Self.encode(state), forKey: Self.storageKey)
        default:
            // A change from another device, or the first sync.
            if let changedKeys, !changedKeys.contains(Self.storageKey) { return }
            pullFromCloud()
        }
    }

    private func pushToCloud() {
        guard syncsWithICloud, let cloud else { return }
        let remote = Self.decode(cloud.data(forKey: Self.storageKey)) ?? ChatSettingsState()
        let merged = remote.merged(with: state)
        if merged != state {
            state = merged
            saved()
        }
        cloud.set(Self.encode(merged), forKey: Self.storageKey)
    }

    // MARK: - Local copy

    private func saved() {
        defaults.set(Self.encode(state), forKey: Self.storageKey)
        onChange?()
    }

    private static func decode(_ data: Data?) -> ChatSettingsState? {
        guard let data else { return nil }
        return try? JSONDecoder().decode(ChatSettingsState.self, from: data)
    }

    private static func encode(_ state: ChatSettingsState) -> Data? {
        try? JSONEncoder().encode(state)
    }
}
