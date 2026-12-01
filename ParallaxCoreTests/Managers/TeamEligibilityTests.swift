//
//  TeamEligibilityTests.swift
//  ParallaxCoreTests
//
//  The server's SP_MASK says which teams are open. The outfit request must
//  name one of them, or the server refuses it. A training mission sets the
//  preferred team to the mission's team, so the first public server joined
//  afterwards has to correct it rather than reuse it.
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class TeamEligibilityTests: XCTestCase {

    private func mask(_ teams: Team...) -> UInt8 {
        UInt8(teams.reduce(0) { $0 | $1.rawValue })
    }

    @MainActor
    func testPreferredTeamClosed_SwitchesToFirstOpenTeam() {
        let manager = GameStateManager()
        manager.preferredTeam = .federation

        manager.updateTeamEligibility(mask: mask(.roman, .kazari))

        XCTAssertEqual(manager.preferredTeam, .roman)
    }

    @MainActor
    func testAfterATrainingMission_ClosedTeamIsStillCorrected() {
        // A mission's own SP_MASK has already been handled once.
        let manager = GameStateManager()
        manager.updateTeamEligibility(mask: mask(.federation))
        manager.preferredTeam = .federation

        // Then a public server where Federation is full.
        manager.updateTeamEligibility(mask: mask(.roman))

        XCTAssertEqual(manager.preferredTeam, .roman)
    }

    @MainActor
    func testPreferredTeamOpen_IsKept() {
        let manager = GameStateManager()
        manager.selectTeam(.kazari)

        manager.updateTeamEligibility(mask: mask(.federation, .kazari))

        XCTAssertEqual(manager.preferredTeam, .kazari, "an open team the player chose is never overridden")
    }

    @MainActor
    func testEmptyMask_LeavesPreferredTeamAlone() {
        let manager = GameStateManager()
        manager.selectTeam(.orion)

        manager.updateTeamEligibility(mask: 0)

        XCTAssertEqual(manager.preferredTeam, .orion)
    }
}
