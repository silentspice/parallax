//
//  TacticalMarks.swift
//  Parallax
//
//  Two small COW comforts on the tactical map (SSS-356), on the Mac, iPad
//  and Apple TV, and COW's detonate limit (SSS-355).
//
//  - The det circle: a red ring round your ship, the reach of "detonate
//    enemy torpedoes", flashed each time you press it (COW local.c,
//    detCircle; Key100 in input.c sets it on every press).
//  - The lock marker: a small triangle on the planet or ship you are locked
//    onto (COW's showLock, on by default; here a switch in Settings). The
//    server's SP_YOU says only that a lock holds, not on what, so like COW
//    the client remembers what it asked for.
//
//  The rules are pure and tested in TacticalMarksTests; the renderer draws.
//

import Foundation
import SwiftUI
import NetrekProtocol

/// What the keymap last did that the map shows: when you last asked to
/// detonate, and what you last asked to lock onto. The keymap writes it and
/// the renderer reads it, both on the main thread.
final class TacticalMarks {
    static let shared = TacticalMarks()

    private(set) var lastDetonate: Date?
    /// When a detonate last went to the server, for the limit.
    private(set) var lastDetonateSent: Date?
    private(set) var lockTarget: LockTarget?

    func noteDetonate(at date: Date, sent: Bool) {
        lastDetonate = date
        if sent { lastDetonateSent = date }
    }

    func noteLock(_ target: LockTarget) {
        lockTarget = target
    }
}

/// One detonate per server frame, as COW 3.3.3: a held key repeats faster
/// than the server acts, and each request costs fuel and heats the weapons.
enum DetonateLimit {
    /// COW's server_fps until a server says otherwise; Parallax doesn't read
    /// the FPS feature, so this is the frame it assumes.
    static let serverFrame: TimeInterval = 1.0 / 50

    static func allows(last: Date?, now: Date) -> Bool {
        guard let last else { return true }
        // A hair of slack so a press exactly one frame later always counts.
        return now.timeIntervalSince(last) >= serverFrame - 0.000_001
    }
}

enum DetCircle {
    /// Classic DETDIST, 1700 Netrek units, in the client's tenths.
    static let radius: Float = 170
    /// How long the ring shows after a press, fading out. COW draws it for
    /// one frame; a little longer is easier to see.
    static let shownFor: TimeInterval = 0.3
    static let lineWidthPoints: Float = 1.5

    /// The ring's width across, in the units `viewWidth` is in.
    static func diameter(viewWidth: Float, visualWidth: Float) -> Float {
        guard visualWidth > 0 else { return 0 }
        return 2 * radius * viewWidth / visualWidth
    }

    /// 1 at the press, down to 0 when `shownFor` has passed.
    static func opacity(lastDetonate: Date?, now: Date) -> Float {
        guard let lastDetonate else { return 0 }
        let elapsed = now.timeIntervalSince(lastDetonate)
        // A hair of slack for the clock's rounding.
        guard elapsed >= 0, elapsed < shownFor - 0.000_001 else { return 0 }
        return Float(1 - elapsed / shownFor)
    }
}

enum LockMarker {
    /// The player's switch (LockMarkerSettingView).
    static let storageKey = "showLockMarker"
    /// COW's showLock is on unless a player turns it off.
    static let shownByDefault = true
    static let sizePoints: Float = 10
    static let gapPoints: Float = 4

    static func isSwitchedOn(in defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: storageKey) as? Bool ?? shownByDefault
    }

    /// What to mark: the target asked for, while the server says a lock of
    /// that kind holds. Orbit and death drop the lock, and the marker goes.
    static func target(requested: LockTarget?, playerLock: Bool, planetLock: Bool) -> LockTarget? {
        switch requested {
        case .player? where playerLock: return requested
        case .planet? where planetLock: return requested
        default: return nil
        }
    }

    struct Spot: Equatable {
        let centre: SIMD2<Float>
        let size: Float
    }

    /// Above the target, pointing down at it: the ship letter and planet
    /// name sit below. In drawable pixels, y down.
    static func place(targetCentre: SIMD2<Float>, targetSize: Float, pixelsPerPoint: Float) -> Spot {
        let size = sizePoints * pixelsPerPoint
        let y = targetCentre.y - targetSize / 2 - gapPoints * pixelsPerPoint - size / 2
        return Spot(centre: SIMD2<Float>(targetCentre.x, y), size: size)
    }
}

/// The switch for the lock marker, next to the server's view edge in
/// Preferences on macOS and Settings on iPad and Apple TV.
struct LockMarkerSettingView: View {
    @AppStorage(LockMarker.storageKey) private var showsMarker = LockMarker.shownByDefault

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Mark What You Are Locked Onto", isOn: $showsMarker)
                #if !os(tvOS)
                .tint(BrandColors.cyan)
                #endif
            Text("Show a small triangle over the planet or ship your ship is locked onto.")
                .font(.footnote)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
