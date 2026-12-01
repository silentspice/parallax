//
//  PlanetImageNameTests.swift
//  ParallaxCoreTests
//
//  Which planet picture Parallax shows (NetrekProtocol+Parallax.swift). The planet's
//  state itself is tested in the NetrekProtocol package.
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class PlanetImageNameTests: XCTestCase {

    var planet: Planet!

    override func setUp() {
        super.setUp()
        planet = Planet(planetId: 10)
    }

    override func tearDown() {
        planet = nil
        super.tearDown()
    }

    /// `Planet.update` applies its change in a `DispatchQueue.main.async`
    /// block. A block queued after it runs after it, so waiting for that
    /// block is exact; a fixed delay is not. The old 0.1 s `asyncAfter`
    /// closures read `self.planet`: if the wait ever timed out, the closure
    /// ran after tearDown set it to nil and crashed the test host, the
    /// "0.000 seconds" failure of SSS-246.
    private func imageName(after update: (Planet) -> Void) -> String {
        let planet = self.planet!
        update(planet)
        let applied = expectation(description: "the update's main-queue block has run")
        DispatchQueue.main.async { applied.fulfill() }
        wait(for: [applied], timeout: 5)
        return planet.imageName(myTeam: .federation)
    }

    // MARK: - Image Name Tests

    func testPlanetImageName_Unknown() {
        XCTAssertEqual(imageName(after: { $0.update(owner: 1, info: 0, flags: 0, armies: 10) }), "planet-unknown", "Unseen planet should show as unknown")
    }

    func testPlanetImageName_Empty() {
        XCTAssertEqual(imageName(after: { $0.update(owner: 1, info: 1, flags: 0, armies: 0) }), "planet-empty", "Planet with no resources should be empty")
    }

    func testPlanetImageName_Army() {
        XCTAssertEqual(imageName(after: { $0.update(owner: 1, info: 1, flags: 0, armies: 5) }), "planet-army", "Planet with >4 armies should show army")
    }

    func testPlanetImageName_Fuel() {
        XCTAssertEqual(imageName(after: { $0.update(owner: 1, info: 1, flags: 0x020, armies: 0) }), "planet-fuel", "Planet with fuel should show fuel")
    }

    func testPlanetImageName_Repair() {
        XCTAssertEqual(imageName(after: { $0.update(owner: 1, info: 1, flags: 0x010, armies: 0) }), "planet-repair", "Planet with repair should show repair")
    }

    func testPlanetImageName_FuelArmy() {
        XCTAssertEqual(imageName(after: { $0.update(owner: 1, info: 1, flags: 0x020, armies: 10) }), "planet-fuel-army", "Planet with fuel and armies")
    }

    func testPlanetImageName_RepairArmy() {
        XCTAssertEqual(imageName(after: { $0.update(owner: 1, info: 1, flags: 0x010, armies: 10) }), "planet-repair-army", "Planet with repair and armies")
    }

    func testPlanetImageName_RepairFuel() {
        XCTAssertEqual(imageName(after: { $0.update(owner: 1, info: 1, flags: 0x030, armies: 0) }), "planet-repair-fuel", "Planet with repair and fuel")
    }

    func testPlanetImageName_RepairFuelArmy() {
        XCTAssertEqual(imageName(after: { $0.update(owner: 1, info: 1, flags: 0x030, armies: 10) }), "planet-repair-fuel-army", "Planet with all resources")
    }
}
