//
//  MissionAccess.swift
//  Parallax
//
//  Which missions the one-time unlock covers, and the rules for opening
//  them (SSS-328; decisions in SSS-237 and SSS-332). Pure functions, so the
//  tests need no catalog, store or StoreKit.
//
//  Which missions are paid is the content's to say: each ClientMission
//  carries `isPaid`, set by the single-player provider (SSS-334). No
//  mission id is named here.
//
//  Rules:
//  - The 8 Advanced and Expert missions are paid. Free missions, the
//    tutorial, Skirmish and online play are never locked.
//  - Without the purchase a paid mission is purchaseLocked, even one
//    finished before. Its stars stay in the saved progress.
//  - Buying opens the first paid mission at once, even if
//    Intermediate is unfinished. The other 7 open in ladder order.
//

import Foundation
import SinglePlayerAPI

enum MissionAccess {
    /// The first paid mission in ladder order: the one buying opens at once.
    static func firstPaidMission(in ladder: [ClientMission]) -> ClientMission? {
        ladder.first { $0.isPaid }
    }

    /// Play-testing: launch a DEBUG build with `-unlockAllMissions` to reach
    /// any mission without the purchase or the ladder. The one place the
    /// flag is read, once per run; false in Release.
    static let unlockEverythingFlag: Bool = {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-unlockAllMissions")
        #else
        return false
        #endif
    }()

    /// The state of one mission row.
    /// - Parameter isPaid: the mission needs the unlock.
    /// - Parameter opensOnPurchase: it is the first paid mission, which
    ///   buying opens at once.
    /// - Parameter unlockEverything: the DEBUG `-unlockAllMissions` flag; it
    ///   skips the purchase lock and the ladder.
    static func status(missionID: String,
                       isPaid: Bool,
                       opensOnPurchase: Bool,
                       unlockRequirement: String?,
                       completed: Set<String>,
                       stars: Int,
                       hasPurchase: Bool,
                       unlockEverything: Bool) -> MissionCompletionStatus {
        let owned = hasPurchase || unlockEverything
        if isPaid && !owned { return .purchaseLocked }
        if completed.contains(missionID) { return .completed(stars: stars) }
        if unlockEverything { return .available }
        if opensOnPurchase { return .available }
        guard let requirement = unlockRequirement else { return .available }
        return completed.contains(requirement) ? .available : .locked
    }

    /// Whether the player has finished every Intermediate mission. The
    /// briefing for the first paid mission uses this for its non-blocking hint
    /// ("Recommended: finish the Intermediate missions first", SSS-329).
    static func hasFinishedIntermediate(_ completed: Set<String>, ladder: [ClientMission]) -> Bool {
        let intermediate = ladder.filter { $0.difficulty == .intermediate }.map(\.id)
        return !intermediate.isEmpty && Set(intermediate).isSubset(of: completed)
    }
}
