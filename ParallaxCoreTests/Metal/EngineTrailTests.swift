//
//  EngineTrailTests.swift
//  ParallaxCoreTests
//
//  The engine trail behind a moving ship reads as a thin, long contrail,
//  not a thick puff (SSS-316 follow-up): each particle starts almost on
//  the ship's rear point, stays small, lives long enough to string out
//  behind the ship, and does not drift sideways.
//

import XCTest
@testable import Parallax

final class EngineTrailTests: XCTestCase {

    /// One game unit is one pixel, centred on the emit point.
    private let origin = SIMD2<Float>(5000, 5000)
    private var camera: ParticleSystem.CameraInfo {
        ParticleSystem.CameraInfo(cameraX: origin.x, cameraY: origin.y,
                                  viewW: 1000, viewH: 1000,
                                  visualWidth: 1000, visualHeight: 1000)
    }
    private let centre = SIMD2<Float>(500, 500)

    private func emitTrail(times: Int = 20) -> ParticleSystem {
        let system = ParticleSystem()
        for _ in 0..<times {
            system.emitTrail(at: origin, color: SIMD3<Float>(1, 1, 0), count: 5)
        }
        return system
    }

    private func distance(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float {
        let d = a - b
        return (d.x * d.x + d.y * d.y).squareRoot()
    }

    func testTrailParticles_StartOnTheShipsPath() {
        let shapes = emitTrail().update(deltaTime: 0, camera: camera)

        XCTAssertFalse(shapes.isEmpty)
        for shape in shapes {
            XCTAssertLessThanOrEqual(distance(shape.position, centre), 1.5,
                                     "a contrail starts on the ship's rear point, not scattered around it")
        }
    }

    func testTrailParticles_AreThin() {
        let shapes = emitTrail().update(deltaTime: 0, camera: camera)

        for shape in shapes {
            XCTAssertLessThanOrEqual(shape.size.x, 3.0, "a contrail is a thin line, not 3 to 6 px puffs")
        }
    }

    func testTrail_OutlivesTheOldPuff() {
        // The old puffs were gone by 0.8 s; a contrail strings out behind the ship.
        let shapes = emitTrail().update(deltaTime: 1.0, camera: camera)

        XCTAssertFalse(shapes.isEmpty, "trail particles are still alive after a second")
    }

    func testTrailParticles_DoNotDriftSideways() {
        let shapes = emitTrail().update(deltaTime: 1.0, camera: camera)

        for shape in shapes {
            XCTAssertLessThanOrEqual(distance(shape.position, centre), 2.5,
                                     "a contrail stays where the ship left it")
        }
    }

    func testDefaultEmit_DropsTwoParticles() {
        // The renderer relies on the default: two a frame per moving ship.
        let system = ParticleSystem()
        system.emitTrail(at: origin, color: SIMD3<Float>(1, 1, 0))

        XCTAssertEqual(system.update(deltaTime: 0, camera: camera).count, 2)
    }

    func testParticlesOffScreen_AreNotDrawn() {
        // Trails from ships outside the view would only use up the
        // renderer's shape limit, which then cuts visible trails short.
        let system = ParticleSystem()
        system.emitTrail(at: origin + SIMD2<Float>(5000, 0), color: SIMD3<Float>(1, 1, 0))
        system.emitTrail(at: origin, color: SIMD3<Float>(1, 1, 0))

        let shapes = system.update(deltaTime: 0, camera: camera)

        XCTAssertEqual(shapes.count, 2, "only the on-screen trail is drawn")
        for shape in shapes {
            XCTAssertLessThanOrEqual(distance(shape.position, centre), 1.5)
        }
    }
}
