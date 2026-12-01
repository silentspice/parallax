//
//  OpenWordingTests.swift
//  ParallaxCoreTests
//
//  Words that used to name the studio or its missions in the open tree (SSS-401): the About tagline,
//  the Mac copyright line, the chat report's footer, the results screen's line about the first paid
//  mission and the Controls screen's button. The open build says something neutral; the studio's own
//  text comes from ParallaxMissions (the provider) or its Studio.xcconfig, and its exact words are held
//  in ParallaxMissions/AppTests (StudioWordingTests).
//

import XCTest
import SinglePlayerAPI
@testable import Parallax

@MainActor
final class OpenWordingTests: XCTestCase {

    private var repo: URL { ClosedPackage.repo }

    // MARK: - About

    func testTheOpenTagline_IsTheOpenClients() {
        XCTAssertEqual(CreditsText.tagline(about: nil),
                       "An open-source Netrek client first developed by Lismond Bernard at Silent Spice, built on Darrell "
                       + "Root's Swift Netrek, and on more than thirty years of other people's Netrek.")
    }

    func testTheStudiosTagline_ComesFromItsAbout() {
        let about = AppAbout(summary: "s", body: "b", tagline: "A client by Example Studio.")
        XCTAssertEqual(CreditsText.tagline(about: about), "A client by Example Studio.")
        XCTAssertEqual(CreditsText.tagline(about: AppAbout(summary: "s", body: "b")), CreditsText.tagline(about: nil),
                       "an About without a tagline keeps the open one")
    }

    // MARK: - The Mac copyright line

    func testTheMacCopyright_ComesFromTheBuildConfig() throws {
        let plist = try String(contentsOf: repo.appendingPathComponent("ParallaxMacOS/Info.plist"), encoding: .utf8)
        XCTAssertTrue(plist.contains("<key>NSHumanReadableCopyright</key>\n\t<string>$(PARALLAX_COPYRIGHT)</string>"))
        let config = try String(contentsOf: repo.appendingPathComponent("Config/Shared.xcconfig"), encoding: .utf8)
        XCTAssertTrue(config.contains("PARALLAX_COPYRIGHT = An open-source Netrek client. See Credits for its authors and licences.\n"))
    }

    // MARK: - The chat report

    func testTheReportFooter_NamesTheStudioOnlyWhenTheConfigDoes() {
        XCTAssertEqual(ChatReportCopy.footer(studioName: ""), "Reports go to the people who run this build of the app.")
        XCTAssertEqual(ChatReportCopy.footer(studioName: "Example Studio"), "Reports go to the Example Studio team.")
    }

    func testTheStudioName_IsReadFromInfoPlist() {
        XCTAssertEqual(StudioConfig(info: ["StudioName": " Example Studio "], bundleID: nil).studioName, "Example Studio")
        XCTAssertEqual(StudioConfig(info: [:], bundleID: nil).studioName, "")
        for plist in ["ParallaxMacOS/Info.plist", "ParallaxiPad/Info.plist", "ParallaxTVOS/Info.plist"] {
            let body = (try? String(contentsOf: repo.appendingPathComponent(plist), encoding: .utf8)) ?? ""
            XCTAssertTrue(body.contains("<key>StudioName</key>\n\t<string>$(PARALLAX_STUDIO_NAME)</string>"), plist)
        }
    }

    // MARK: - The results screen

    private func ladder() -> [ClientMission] {
        var free = MissionFixtures.basicMission(id: "free-one", title: "Free One", difficulty: .intermediate)
        free.isPaid = false
        var first = MissionFixtures.basicMission(id: "paid-one", title: "Paid One", difficulty: .advanced)
        first.isPaid = true
        var second = MissionFixtures.basicMission(id: "paid-two", title: "Paid Two", difficulty: .expert)
        second.isPaid = true
        return [free, first, second]
    }

    func testTheResultsLead_NamesTheProvidersFirstPaidMission() {
        let catalog = makeCatalog(provider: FakeSinglePlayerProvider(missions: ladder()))
        XCTAssertEqual(catalog.unlockResultsLead, "Next is Paid One, the first of 2 Advanced and Expert missions.")
        XCTAssertNil(makeCatalog(provider: NoSinglePlayerProvider()).unlockResultsLead, "no paid mission, no line")
    }

    // MARK: - The Controls screen

    func testTheControlsScreen_NamesTheFirstTutorialMission() {
        XCTAssertEqual(ControlsCopy.flyButton(tutorialTitle: "First Hop"), "Fly First Hop")
        XCTAssertEqual(ControlsCopy.intro(schemeTitle: "Game Controller", tutorialTitle: "First Hop"),
                       "Here are the controls for your game controller. First Hop lets you try them.")
        XCTAssertEqual(ControlsCopy.intro(schemeTitle: "Keyboard", tutorialTitle: nil),
                       "Here are the controls for your keyboard.")
    }

    // MARK: - The screenshot flags

    func testTheDebugScreens_PickTheLastTutorialAndTheLastIntermediateMission() {
        var tutorialOne = MissionFixtures.basicMission(id: "t-one")
        tutorialOne.tutorialSteps = [MissionFixtures.tutorialStep]
        var tutorialTwo = MissionFixtures.basicMission(id: "t-two")
        tutorialTwo.tutorialSteps = [MissionFixtures.tutorialStep]
        let missions = [tutorialOne, tutorialTwo] + ladder()
        XCTAssertEqual(PlayMenuDebug.briefingMission(in: missions)?.id, "t-two")
        XCTAssertEqual(PlayMenuDebug.unlockResultsMission(in: missions)?.id, "free-one")
        XCTAssertNil(PlayMenuDebug.briefingMission(in: []))
    }
}
