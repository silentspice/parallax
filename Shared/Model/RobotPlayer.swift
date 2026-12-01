//
//  RobotPlayer.swift
//  Parallax
//
//  Tells robots from people in the player lists (SSS-267). The server
//  sends each player's login in SP_PL_LOGIN, so no server query is needed.
//

import SwiftUI
import NetrekProtocol

enum RobotRule {
    /// Pre-T robots log in as "Pre_T_Robot!"; port 2591 cuts that to
    /// "Pre_T_Robo", so this one is a prefix.
    private static let preTPrefix = "pre_t_robo"
    /// Logins matched whole, lowercased, so a person whose login only
    /// starts like one ("robotfan") is not tagged:
    /// - "robot": the Independent starbase Kathy.
    /// - "robotmk2": the embedded engine's Skirmish and mission bots.
    /// - "trainingbot": the embedded engine's training bots.
    private static let logins: Set<String> = ["robot", "robotmk2", "trainingbot"]

    /// True when this login belongs to a robot. Not case sensitive.
    static func isRobot(login: String) -> Bool {
        let lowered = login.trimmingCharacters(in: .whitespaces).lowercased()
        return lowered.hasPrefix(preTPrefix) || logins.contains(lowered)
    }
}

extension ChatPlayer {
    var isRobot: Bool { RobotRule.isRobot(login: login) }
}

extension Player {
    var isRobot: Bool { RobotRule.isRobot(login: login) }
}

/// A small, quiet cpu icon that VoiceOver reads as "Robot".
struct RobotBadge: View {
    var body: some View {
        Image(systemName: "cpu")
            .imageScale(.small)
            .opacity(0.7)
            .accessibilityLabel("Robot")
    }
}
