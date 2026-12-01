//
//  StudioConfig.swift
//  Parallax
//
//  What the studio supplies when it builds the App Store apps (SSS-392).
//  The values are build settings (Config/Shared.xcconfig has placeholders,
//  ../ParallaxMissions/Config/Studio.xcconfig has the real ones), baked into
//  each app's Info.plist. A build without the studio config gets empty values,
//  so Game Center and chat reports stay off, and a fork's players
//  never write to the studio's inbox.
//

import Foundation
import SinglePlayerAPI

struct StudioConfig: Equatable {
    /// The start of every Game Center achievement and leaderboard ID. Empty means none.
    let gameCenterIDPrefix: String
    /// The Keychain service that holds the saved Netrek passwords.
    let keychainService: String
    /// Where a chat report is emailed. Empty means no reports.
    let chatReportAddress: String
    /// The StoreKit product ID of the unlock.
    let unlockProductID: String
    /// The studio's support email, and its website and privacy page as web
    /// addresses without `https://`. Empty in an open-source build, which
    /// shows no studio contact (SSS-398).
    let supportEmail: String
    let websiteAddress: String
    let privacyPageAddress: String
    /// What the app is called under its icon (CFBundleDisplayName), "Parallax" when unset.
    let displayName: String
    /// The studio's name, for "Reports go to the ... team." (SSS-401). Empty in an open-source build.
    let studioName: String

    /// `info` is the app's Info.plist. A build setting that never got a value
    /// (still reads `$(NAME)`) counts as empty.
    init(info: [String: Any]?, bundleID: String?) {
        func value(_ key: String) -> String {
            let text = (info?[key] as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
            return text.hasPrefix("$(") ? "" : text
        }
        let bundle = bundleID ?? "parallax"
        gameCenterIDPrefix = value("GameCenterIDPrefix")
        let service = value("KeychainService")
        keychainService = service.isEmpty ? bundle + ".netrek-name" : service
        chatReportAddress = value("ChatReportAddress")
        let product = value("UnlockProductID")
        unlockProductID = product.isEmpty ? bundle + ".advanced" : product
        supportEmail = value("SupportEmail")
        websiteAddress = Self.webAddress(value("WebsiteAddress"))
        privacyPageAddress = Self.webAddress(value("PrivacyPageAddress"))
        let name = value("CFBundleDisplayName")
        displayName = name.isEmpty ? "Parallax" : name
        studioName = value("StudioName")
    }

    /// A web address as stored: no scheme and no trailing slash, whichever way it was written.
    static func webAddress(_ written: String) -> String {
        var text = written.trimmingCharacters(in: .whitespacesAndNewlines)
        for scheme in ["https://", "http://"] where text.lowercased().hasPrefix(scheme) {
            text = String(text.dropFirst(scheme.count))
        }
        while text.hasSuffix("/") { text.removeLast() }
        return text
    }

    /// `https://` and the address; characters a URL can't hold are percent-encoded, so any
    /// non-empty address gives a link.
    private static func httpsURL(_ address: String, suffix: String = "") -> URL? {
        guard !address.isEmpty else { return nil }
        let text = "https://" + address + suffix
        if let url = URL(string: text) { return url }
        return text.addingPercentEncoding(withAllowedCharacters: CharacterSet.urlHostAllowed
            .union(.urlPathAllowed).union(.urlQueryAllowed).subtracting(CharacterSet(charactersIn: " "))).flatMap { URL(string: $0) }
    }

    var supportURL: URL? {
        supportEmail.isEmpty ? nil : URL(string: "mailto:\(supportEmail)?subject=Parallax")
    }

    var websiteURL: URL? {
        Self.httpsURL(websiteAddress, suffix: "/?utm_source=parallax-app&utm_medium=credits")
    }

    var privacyURL: URL? { Self.httpsURL(privacyPageAddress) }

    /// The Apple TV About card's line, which can't open links: the website and the email.
    var contactFooter: String? {
        let parts = [websiteAddress, supportEmail].filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: "  \u{00B7}  ")
    }

    /// The privacy page as shown, with no `https://`.
    var privacyPageDisplay: String? { privacyPageAddress.isEmpty ? nil : privacyPageAddress }

    /// The privacy page, for a sink's Settings card (SSS-402); nil when the build has none.
    var privacyPage: WebLink? {
        guard let display = privacyPageDisplay, let url = privacyURL else { return nil }
        return WebLink(display: display, url: url)
    }

    /// This app's own config.
    static let current = StudioConfig(info: Bundle.main.infoDictionary, bundleID: Bundle.main.bundleIdentifier)
}

/// The Game Center achievement and leaderboard IDs: the prefix and the name.
/// With no prefix there are none, and nothing is reported.
struct GameCenterIDs {
    let prefix: String

    static let current = GameCenterIDs(prefix: StudioConfig.current.gameCenterIDPrefix)

    private func id(_ name: String) -> String? { prefix.isEmpty ? nil : prefix + "." + name }

    func achievement(_ badge: MissionBadge) -> String? { id(badge.rawValue) }
    var missionsCompletedLeaderboard: String? { id("missions_completed") }
    var totalStarsLeaderboard: String? { id("total_stars") }
}
