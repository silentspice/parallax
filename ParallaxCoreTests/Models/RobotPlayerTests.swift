//
//  RobotPlayerTests.swift
//  ParallaxCoreTests
//
//  The rule that tells robots from people in the player lists (SSS-267).
//

import XCTest
@testable import Parallax

final class RobotPlayerTests: XCTestCase {
    func testPreTRobotLogins_AreRobots() {
        XCTAssertTrue(RobotRule.isRobot(login: "Pre_T_Robot!"))
        XCTAssertTrue(RobotRule.isRobot(login: "Pre_T_Robo"))
        XCTAssertTrue(RobotRule.isRobot(login: "pre_t_robo"))
    }

    func testKathyLogin_IsRobot() {
        XCTAssertTrue(RobotRule.isRobot(login: "Robot"))
        XCTAssertTrue(RobotRule.isRobot(login: "ROBOT"))
    }

    func testEmbeddedEngineLogins_AreRobots() {
        XCTAssertTrue(RobotRule.isRobot(login: "RobotMk2"))
        XCTAssertTrue(RobotRule.isRobot(login: "TrainingBot"))
    }

    func testPeopleAndGuests_AreNotRobots() {
        XCTAssertFalse(RobotRule.isRobot(login: ""))
        XCTAssertFalse(RobotRule.isRobot(login: "jimv"))
        XCTAssertFalse(RobotRule.isRobot(login: "guest"))
        XCTAssertFalse(RobotRule.isRobot(login: "Pre_T_Player"))
    }

    func testLoginsThatOnlyStartLikeARobot_AreNotRobots() {
        XCTAssertFalse(RobotRule.isRobot(login: "robotfan"))
        XCTAssertFalse(RobotRule.isRobot(login: "RobotMk3"))
        XCTAssertFalse(RobotRule.isRobot(login: "TrainingBotFan"))
    }

    func testChatPlayerUsesTheLogin() {
        let robot = ChatPlayer(slot: 0, name: "Eradicator", login: "Pre_T_Robot!", host: "10.0.0.1", label: "R0")
        let human = ChatPlayer(slot: 1, name: "Robot Fan", login: "fan", host: "10.0.0.2", label: "F1")
        XCTAssertTrue(robot.isRobot)
        XCTAssertFalse(human.isRobot, "a name alone does not make a robot")
    }
}
