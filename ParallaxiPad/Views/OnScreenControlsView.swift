//
//  OnScreenControlsView.swift
//  ParallaxiPad
//
//  The on-screen controller's look (SSS-215, from the SSS-216 mockup): a
//  steer stick on the left, an aim stick and four round buttons on the
//  right, Slower and Faster above them. GameController's own drawing can't
//  be coloured, sized or placed, so the GCVirtualController runs hidden and
//  these views feed it: each touch becomes a stick position or a button
//  value, and the app sees an ordinary game controller as before.
//

import GameController
import SwiftUI
import NetrekProtocol

struct OnScreenControlsView: View {
    @ObservedObject var me: Player
    @Environment(\.keymapController) var keymapController

    var body: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 18) {
                speedButton("Slower", systemImage: "minus", command: .speedDecrease)
                VirtualStick(element: GCInputLeftThumbstick, diameter: 170, label: "Steer")
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 18) {
                speedButton("Faster", systemImage: "plus", command: .speedIncrease)
                HStack(alignment: .bottom, spacing: 22) {
                    VirtualStick(element: GCInputRightThumbstick, diameter: 130, label: "Aim")
                    buttonDiamond
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 20)
    }

    /// Torpedo at the bottom, under the thumb; Laser beside it; Shields and
    /// Cloak above. The letters match a real controller's: A, B, X, Y.
    private var buttonDiamond: some View {
        let step: CGFloat = 70
        return ZStack {
            VirtualButton(element: GCInputButtonY, title: "Cloak", systemImage: "eye.slash", tint: .purple, isOn: me.cloak)
                .offset(y: -step)
            VirtualButton(element: GCInputButtonX, title: "Shields", systemImage: "shield", tint: .green, isOn: me.shieldsUp)
                .offset(x: -step)
            VirtualButton(element: GCInputButtonB, title: "Laser", systemImage: "bolt", tint: .cyan, isOn: false)
                .offset(x: step)
            VirtualButton(element: GCInputButtonA, title: "Torpedo", systemImage: "scope", tint: .orange, isOn: false)
                .offset(y: step)
        }
        .frame(width: 2 * step + VirtualButton.size, height: 2 * step + VirtualButton.size)
    }

    private func speedButton(_ title: String, systemImage: String, command: Command) -> some View {
        Button { keymapController?.execute(command, location: nil) } label: {
            Label(title, systemImage: systemImage)
        }
        .buttonStyle(InGameButtonStyle())
    }
}

// MARK: - Stick

/// A thumbstick: drag the knob anywhere in the ring; it springs back when
/// let go. The position goes to the hidden virtual controller as -1...1,
/// with up positive as on a real stick.
struct VirtualStick: View {
    let element: String
    let diameter: CGFloat
    let label: String

    @State private var knob: CGSize = .zero

    private var radius: CGFloat { diameter / 2 }
    private var knobDiameter: CGFloat { diameter * 0.42 }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(Color.black.opacity(0.45))
                    .overlay(Circle().stroke(Color.white.opacity(0.28), lineWidth: 2))
                Circle()
                    .fill(Color.white.opacity(knob == .zero ? 0.28 : 0.45))
                    .overlay(Circle().stroke(Color.white.opacity(0.5), lineWidth: 1))
                    .frame(width: knobDiameter, height: knobDiameter)
                    .offset(knob)
            }
            .frame(width: diameter, height: diameter)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in move(to: drag.location) }
                    .onEnded { _ in move(to: nil) }
            )
            Text(label)
                .font(.caption)
                .foregroundColor(.white.opacity(0.7))
        }
        .accessibilityElement()
        .accessibilityLabel(label)
    }

    /// `point` in the ring's own coordinates; nil when the finger lifts.
    private func move(to point: CGPoint?) {
        guard let point else {
            withAnimation(.spring(response: 0.2, dampingFraction: 0.7)) { knob = .zero }
            OnScreenControllerHost.shared.setPosition(.zero, stick: element)
            return
        }
        let travel = radius - knobDiameter / 2
        var dx = point.x - radius, dy = point.y - radius
        let distance = (dx * dx + dy * dy).squareRoot()
        if distance > travel {
            dx *= travel / distance
            dy *= travel / distance
        }
        knob = CGSize(width: dx, height: dy)
        OnScreenControllerHost.shared.setPosition(CGPoint(x: dx / travel, y: -dy / travel), stick: element)
    }
}

// MARK: - Button

/// A round button with a symbol and a word, tinted by what it does. Held
/// down it reads as pressed on the virtual controller; Shields and Cloak
/// stay lit while they're on.
struct VirtualButton: View {
    static let size: CGFloat = 66

    let element: String
    let title: String
    let systemImage: String
    let tint: Color
    let isOn: Bool

    @State private var pressed = false

    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: systemImage)
                .font(.system(size: 20, weight: .semibold))
            Text(title)
                .font(.system(size: 10, weight: .semibold))
        }
        .foregroundColor(.white)
        .frame(width: Self.size, height: Self.size)
        .background(Circle().fill(fill))
        .overlay(Circle().stroke(tint, lineWidth: 2.5))
        .scaleEffect(pressed ? 0.92 : 1)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in press(true) }
                .onEnded { _ in press(false) }
        )
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            press(true)
            press(false)
        }
    }

    private var fill: Color {
        if pressed { return tint.opacity(0.55) }
        return isOn ? tint.opacity(0.35) : Color.black.opacity(0.55)
    }

    private func press(_ down: Bool) {
        guard down != pressed else { return }
        pressed = down
        OnScreenControllerHost.shared.setPressed(down, button: element)
    }
}
