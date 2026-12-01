//
//  ControllerNotice.swift
//  Parallax
//
//  "Game controller connected" as a short toast in the game (SSS-366). It
//  used to be posted as a game message, and with nothing else arriving in
//  a mission it sat on the message line for the whole game. Now
//  GameControllerManager records the event here, and the game screen shows
//  it for about 3 seconds, only if it happened after the game started: a
//  controller already connected at the start says nothing.
//

import SwiftUI

@MainActor
final class ControllerNotice: ObservableObject {
    nonisolated static let shared = ControllerNotice()

    enum Event: Equatable {
        case connected
        case disconnected

        var text: String {
            switch self {
            case .connected: return "Game controller connected"
            case .disconnected: return "Game controller disconnected"
            }
        }
    }

    struct Record: Equatable {
        let id: Int
        let event: Event
        let at: Date
    }

    /// How long the toast stays on screen.
    nonisolated static let toastDuration: TimeInterval = 3

    @Published private(set) var latest: Record?
    private var nextID = 0

    nonisolated init() {}

    /// Called from GameControllerManager, on whatever queue it is on.
    nonisolated func post(_ event: Event) {
        let now = Date()
        DispatchQueue.main.async {
            MainActor.assumeIsolated { self.record(event, at: now) }
        }
    }

    func record(_ event: Event, at time: Date) {
        nextID += 1
        latest = Record(id: nextID, event: event, at: time)
    }

    /// The toast to show now, in a game that started at `gameStartedAt`.
    func toast(gameStartedAt: Date?, now: Date) -> Event? {
        guard let latest, let gameStartedAt, latest.at >= gameStartedAt,
              now.timeIntervalSince(latest.at) < Self.toastDuration else { return nil }
        return latest.event
    }

    /// Seconds until the newest toast goes, 0 when it has gone.
    func secondsLeft(now: Date) -> TimeInterval {
        guard let latest else { return 0 }
        return max(0, Self.toastDuration - now.timeIntervalSince(latest.at))
    }
}

/// The toast, for the game screens. It counts the game as started when it
/// first appears, so put it on the game screen only.
struct ControllerToastView: View {
    @ObservedObject private var notice = ControllerNotice.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var gameStartedAt = Date()
    @State private var now = Date()

    var body: some View {
        ZStack {
            if let event = notice.toast(gameStartedAt: gameStartedAt, now: now) {
                Label(event.text, systemImage: "gamecontroller.fill")
                    .font(.headline)
                    .foregroundStyle(BrandColors.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(BrandColors.navyDeep.opacity(0.85)))
                    .overlay(Capsule().strokeBorder(BrandColors.cyan.opacity(0.6), lineWidth: 1))
                    .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        .task(id: notice.latest?.id) {
            now = Date()
            let wait = notice.secondsLeft(now: now)
            guard wait > 0 else { return }
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.4)) { now = Date() }
        }
    }
}
