//
//  KeychainService.swift
//  Parallax
//
//  Created by Darrell Root on 3/15/19.
//  Copyright © 2019 Network Mom LLC. All rights reserved.
//
//  Netrek passwords in the Keychain, one item per name (SSS-286). With
//  `synchronizable` the item goes in iCloud Keychain, so the name works
//  on the player's other Macs and iPads. Apple TV can save such items but
//  never syncs them, so it keeps its own.
//

import Foundation
import Security

/// Where Netrek passwords are kept; tests pass `MemoryPasswordStore`.
protocol PasswordStore: AnyObject {
    func password(for account: String) -> String?
    /// Nil removes it.
    func setPassword(_ password: String?, for account: String)
}

final class KeychainPasswordStore: PasswordStore {
    let service: String
    let synchronizable: Bool
    /// The Mac's login keychain held the passwords before iCloud sync;
    /// iCloud Keychain items live in the data protection keychain.
    let dataProtection: Bool

    init(service: String, synchronizable: Bool, dataProtection: Bool = true) {
        self.service = service
        self.synchronizable = synchronizable
        self.dataProtection = dataProtection
    }

    private func query(_ account: String) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        #if os(macOS)
        if dataProtection {
            query[kSecUseDataProtectionKeychain as String] = true
        }
        #endif
        return query
    }

    func password(for account: String) -> String? {
        var search = query(account)
        // Synced or not, whichever is there.
        if dataProtection {
            search[kSecAttrSynchronizable as String] = kSecAttrSynchronizableAny
        }
        search[kSecReturnData as String] = true
        search[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(search as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func setPassword(_ password: String?, for account: String) {
        var remove = query(account)
        if dataProtection {
            remove[kSecAttrSynchronizable as String] = kSecAttrSynchronizableAny
        }
        SecItemDelete(remove as CFDictionary)
        guard let password, let data = password.data(using: .utf8) else { return }

        var add = query(account)
        add[kSecValueData as String] = data
        if synchronizable {
            add[kSecAttrSynchronizable as String] = true
            // Synced items can't be device-only; readable once the device
            // has been unlocked since starting.
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        }
        var status = SecItemAdd(add as CFDictionary, nil)
        if status != errSecSuccess && synchronizable {
            // No iCloud Keychain here: keep it on this device instead.
            add[kSecAttrSynchronizable as String] = nil
            status = SecItemAdd(add as CFDictionary, nil)
        }
        if status != errSecSuccess {
            GameLogger.debug("Keychain save failed: \(status)", category: .connection)
        }
    }
}

/// Passwords kept in memory only: tests, and the test host app.
final class MemoryPasswordStore: PasswordStore {
    private(set) var passwords: [String: String] = [:]

    init(_ passwords: [String: String] = [:]) {
        self.passwords = passwords
    }

    func password(for account: String) -> String? {
        passwords[account]
    }

    func setPassword(_ password: String?, for account: String) {
        passwords[account] = password
    }
}
