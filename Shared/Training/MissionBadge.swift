//
//  MissionBadge.swift
//  Parallax
//
//  Which of the 13 badges (SSS-252) a player's progress has earned, and
//  which a run has just earned. The badge art is not part of this
//  repository.
//

import Foundation
import SinglePlayerAPI

// The badges themselves live in the SinglePlayerAPI package (SSS-334).
// Which ones a player has earned depends on saved progress, so the rules
// are here.
extension MissionBadge {
    /// Every badge a player's saved progress has earned, given the missions.
    static func earned(in progress: ClientMissionProgress, missions: [ClientMission]) -> Set<MissionBadge> {
        // Only missions still in the list count: saved progress can hold
        // one the provider has dropped or renamed.
        let listed = Set(missions.map(\.id))
        let done = progress.completedMissions.intersection(listed)
        let finished = missions.filter { done.contains($0.id) }
        func tierDone(_ difficulty: MissionDifficulty) -> Bool {
            let tier = missionIDs(missions, difficulty: difficulty)
            return !tier.isEmpty && Set(tier).isSubset(of: done)
        }
        var result: Set<MissionBadge> = []
        for badge in allCases {
            switch badge {
            case .firstFlight, .survivor, .liberator, .graduate:
                if finished.contains(where: { $0.badge == badge }) { result.insert(badge) }
            case .starbaseCaptain:
                if finished.contains(where: { $0.shipType == .starbase }) { result.insert(badge) }
            case .speedDemon:
                if progress.bestTimes.values.contains(where: { $0 < speedDemonLimit }) { result.insert(badge) }
            case .perfectionist:
                if progress.bestDeathCounts.values.contains(0) { result.insert(badge) }
            case .basicTraining: if tierDone(.beginner) { result.insert(badge) }
            case .combatReady: if tierDone(.intermediate) { result.insert(badge) }
            case .acePilot: if tierDone(.advanced) { result.insert(badge) }
            case .expertTactician: if tierDone(.expert) { result.insert(badge) }
            case .fleetCommander:
                if !missions.isEmpty, done.count >= missions.count { result.insert(badge) }
            case .flawless:
                let perfect = done.filter { progress.starRating(for: $0) >= 3 }
                if !missions.isEmpty, perfect.count >= missions.count { result.insert(badge) }
            }
        }
        return result
    }

    /// Badges a run earned for the first time: in the progress after it, not before.
    static func newlyEarned(before: ClientMissionProgress, after: ClientMissionProgress,
                            missions: [ClientMission]) -> [MissionBadge] {
        let already = earned(in: before, missions: missions)
        let now = earned(in: after, missions: missions)
        return allCases.filter { now.contains($0) && !already.contains($0) }
    }
}
