//
//  SinglePlayerAvailability.swift
//  Parallax
//
//  What the app offers for the single-player provider it has (SSS-334). The seam's types and protocols
//  are in the SinglePlayerAPI package; each file that uses them imports it. Nothing in this folder imports the game engine;
//  SinglePlayerSeamTests checks that.
//

import Foundation
import NetrekProtocol
import SinglePlayerAPI

/// What the Play menu and Settings offer, given a provider. Online play is
/// never affected: it uses NetrekProtocol only.
struct SinglePlayerAvailability: Equatable {
    let showsTutorial: Bool
    let showsMissions: Bool
    let showsSkirmish: Bool
    /// The offer card, the list header and Restore Purchases. Without a
    /// paid mission there is nothing to buy.
    let showsUnlock: Bool
    let showsPlayOnline = true
    /// The studio's Game Center ID prefix; empty when the build has none.
    let gameCenterPrefix: String
    /// Game Center's achievements and leaderboards are all single-player,
    /// so the open build never signs in, and nor does a build with no ID
    /// prefix (no studio config).
    var usesGameCenter: Bool { (showsMissions || showsSkirmish) && !gameCenterPrefix.isEmpty }
    @MainActor
    init(missions: [ClientMission], offersSkirmish: Bool,
         gameCenterPrefix: String = StudioConfig.current.gameCenterIDPrefix) {
        self.gameCenterPrefix = gameCenterPrefix
        showsMissions = !missions.isEmpty
        showsTutorial = missions.contains(where: \.isTutorial)
        showsSkirmish = offersSkirmish
        showsUnlock = missions.contains { $0.isPaid }
    }

    @MainActor
    init(provider: any SinglePlayerProvider) {
        self.init(missions: provider.missions, offersSkirmish: provider.offersSkirmish)
    }

    /// The one line the Play menu shows when single-player is missing.
    var notice: String? {
        guard !showsMissions, !showsSkirmish else { return nil }
        return "Missions and Skirmish are not part of the open-source build."
    }
}
