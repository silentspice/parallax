//
//  AnalyticsSink.swift
//  SinglePlayerAPI
//
//  Where the app's events go (SSS-402). The open build has no sink: its
//  provider returns nil, the events go nowhere, and Settings shows no switch
//  for them. The studio's package supplies its own sink. Nothing here sends
//  anything or names a service.
//

import SwiftUI

/// Takes the app's events. The app hands over each event's name and parameters as it reports
/// them; the sink decides everything else: whether the player has turned it off, that debug
/// builds and test hosts stay quiet, and where the events go.
public protocol AnalyticsSink: AnyObject, Sendable {
    /// One event, in the order the app reports them. May be called from any thread.
    func send(_ name: String, parameters: [String: String])

    /// The sink's part of Settings: its switch and what it covers, shown in a card of the app's.
    /// `accent` tints the switch where the platform tints one; `privacyPage` is the build's
    /// privacy page, when it has one.
    @MainActor
    func settingView(accent: Color, privacyPage: WebLink?) -> AnyView
}

/// A web page as shown (no `https://`) and as opened.
public struct WebLink: Equatable, Sendable {
    public let display: String
    public let url: URL

    public init(display: String, url: URL) {
        self.display = display
        self.url = url
    }
}

/// The licence notice of a package the studio's build adds, for the Credits screen.
public struct PackageNotice: Equatable, Sendable {
    public let name: String
    public let url: String
    /// "MIT License" or "Apache License 2.0".
    public let license: String
    /// The MIT copyright and permission notice, or the package's Apache NOTICE file.
    public let text: String

    public init(name: String, url: String, license: String, text: String) {
        self.name = name
        self.url = url
        self.license = license
        self.text = text
    }
}
