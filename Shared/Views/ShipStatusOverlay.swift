//
//  ShipStatusOverlay.swift
//  Parallax
//
//  Compact graphical HUD: shields, hull, fuel, speed and kills, army pips,
//  and weapon and engine heat. Shields and hull are the boldest bars, then
//  fuel (it decides when to go home); heat is thinner and dimmer. Every row
//  has an icon and a number as well as colour, and its own VoiceOver label
//  (SSS-273, SSS-274). The numbers and words come from ShipStatusReadout.
//  Where both top corners are free (Mac, Apple TV) the rows split into two
//  panels, condition left and flight right, so one corner isn't crowded.
//

import SwiftUI
import NetrekProtocol

// MARK: - Player adapter

struct ShipStatusOverlay: View {
    @ObservedObject var me: Player
    var showNumbers: Bool = true
    /// Which rows this panel shows (StatusPanelSection).
    var section: StatusPanelSection = .all

    var body: some View {
        if me.slotStatus == .alive {
            let ship = me.ship ?? .cruiser
            let limits = ShipLimits.of(ship)
            StatusBars(
                shield: me.shieldStrength,
                maxShield: limits.maxShield,
                shieldsUp: me.shieldsUp,
                damage: me.damage,
                maxDamage: limits.maxDamage,
                fuel: me.fuel,
                maxFuel: limits.maxFuel,
                speed: me.speed,
                maxSpeed: limits.maxSpeed,
                kills: me.kills,
                armies: me.armies,
                maxArmies: limits.maxArmies,
                weaponsTemp: me.weaponsTemp,
                maxWeaponsTemp: limits.maxWeaponsTemp,
                engineTemp: me.engineTemp,
                maxEngineTemp: limits.maxEngineTemp,
                showNumbers: showNumbers,
                ship: ship,
                team: me.team,
                section: section
            )
        }
    }
}

// MARK: - Bars (presentation only, plain values)

/// Shared sizes, so every row's icon, bar and number line up.
enum StatusLayout {
    static let iconWidth: CGFloat = 26
    static let barWidth: CGFloat = 80
    static let labelWidth: CGFloat = 50
    /// Bar heights by importance: shields and hull, then fuel, then heat.
    static let primaryBar: CGFloat = 14
    static let fuelBar: CGFloat = 12
    static let heatBar: CGFloat = 8
}

struct StatusBars: View {
    let shield: Int
    let maxShield: Int
    var shieldsUp: Bool = true
    let damage: Int
    let maxDamage: Int
    var fuel: Int = 10000
    var maxFuel: Int = 10000
    var speed: Int = 0
    var maxSpeed: Int = 9
    var kills: Double = 0
    let armies: Int
    let maxArmies: Int
    let weaponsTemp: Int
    let maxWeaponsTemp: Int
    let engineTemp: Int
    let maxEngineTemp: Int
    var showNumbers: Bool = true
    /// The class whose silhouette marks the hull bar (SSS-254).
    var ship: ShipType = .cruiser
    /// Whose family of ships that silhouette comes from.
    var team: Team = .federation
    /// Which rows to draw; the rest are left out, not hidden.
    var section: StatusPanelSection = .all

    private var armyCapacity: Int {
        ShipStatusReadout.armyCapacity(kills: kills, assault: ship == .assault, classLimit: maxArmies)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Shields — when down, dim the row and show an icon variant so the
            // player notices even at full strength their hull is exposed.
            if section.shows(.shields) {
                StatusBar(
                    icon: shieldsUp ? "shield.lefthalf.filled" : "shield.slash.fill",
                    value: shield, max: maxShield,
                    inverted: false,
                    showNumber: showNumbers,
                    accessibilityLabel: "Shields",
                    accessibilityValue: "\(shield) of \(maxShield), " + (shieldsUp ? "up" : "down")
                )
                .opacity(shieldsUp ? 1.0 : 0.4)
            }

            if section.shows(.hull) {
                StatusBar(
                    icon: "airplane",
                    value: damage, max: maxDamage,
                    inverted: true,
                    showNumber: showNumbers,
                    ship: ship,
                    team: team,
                    accessibilityLabel: "Hull damage",
                    accessibilityValue: "\(damage) of \(maxDamage)"
                )
            }

            if section.shows(.fuel) {
                StatusBar(
                    icon: "fuelpump.fill",
                    value: fuel, max: maxFuel,
                    inverted: false,
                    display: ShipStatusReadout.fuelText(fuel),
                    showNumber: showNumbers,
                    height: StatusLayout.fuelBar,
                    accessibilityLabel: "Fuel",
                    accessibilityValue: ShipStatusReadout.fuelAccessibility(fuel: fuel, maxFuel: maxFuel)
                )
            }

            if section.shows(.speedKills) {
                SpeedKillsRow(speed: speed, maxSpeed: maxSpeed, kills: kills)
            }

            if section.shows(.armies) {
                ArmyPipsRow(armies: armies, capacity: armyCapacity, maxArmies: maxArmies, showNumber: showNumbers)
            }

            // Heat is secondary: thinner, dimmer bars, each marked with a
            // thermometer so it can't be read as fuel. Percent, because raw
            // server values are 4-digit noise.
            Group {
                if section.shows(.weaponHeat) {
                    StatusBar(
                        icon: "bolt.fill",
                        value: weaponsTemp, max: maxWeaponsTemp,
                        inverted: true,
                        display: ShipStatusReadout.percent(weaponsTemp, of: maxWeaponsTemp),
                        showNumber: showNumbers,
                        height: StatusLayout.heatBar,
                        heat: true,
                        accessibilityLabel: "Weapon heat",
                        accessibilityValue: ShipStatusReadout.percent(weaponsTemp, of: maxWeaponsTemp)
                    )
                }
                if section.shows(.engineHeat) {
                    StatusBar(
                        icon: "engine.combustion.fill",
                        value: engineTemp, max: maxEngineTemp,
                        inverted: true,
                        display: ShipStatusReadout.percent(engineTemp, of: maxEngineTemp),
                        showNumber: showNumbers,
                        height: StatusLayout.heatBar,
                        heat: true,
                        accessibilityLabel: "Engine heat",
                        accessibilityValue: ShipStatusReadout.percent(engineTemp, of: maxEngineTemp)
                    )
                }
            }
            .opacity(0.7)
        }
        .padding(12)
        // Fixed dark fill rather than .regularMaterial — on real tvOS
        // hardware the system material renders much lighter than the
        // simulator preview suggests, washing out the white labels. Dark
        // enough that planet names behind the panel don't show through.
        .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(section.accessibilityLabel)
    }
}

// MARK: - Speed and kills

/// "Warp 6 / 9" in the bar column, "Kills 1.4" in the number column. Text, not a bar: both are read
/// as numbers. Always shown, even with numbers hidden.
struct SpeedKillsRow: View {
    let speed: Int
    let maxSpeed: Int
    let kills: Double

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "speedometer")
                .font(.caption)
                .foregroundStyle(.white)
                .frame(width: StatusLayout.iconWidth, alignment: .trailing)
                .accessibilityHidden(true)
            Text(ShipStatusReadout.speedText(speed: speed, maxSpeed: maxSpeed))
                .font(.caption.monospacedDigit())
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(.white.opacity(0.85))
                .frame(minWidth: StatusLayout.barWidth, alignment: .leading)
                .accessibilityLabel(ShipStatusReadout.speedAccessibility(speed: speed, maxSpeed: maxSpeed))
            // In the number column, so it ends where the other rows do.
            Text(ShipStatusReadout.killsAccessibility(kills))
                .font(.caption.monospacedDigit())
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(.white.opacity(0.85))
                .frame(minWidth: StatusLayout.labelWidth, alignment: .trailing)
        }
    }
}

// MARK: - Army pips (discrete count) or numeric pill (high-cap ships)

/// Filled = armies on board, hollow = room earned with kills, dim = locked
/// until more kills. The number reads "carried / can carry now".
struct ArmyPipsRow: View {
    let armies: Int
    /// How many the player may carry now (ShipStatusReadout.armyCapacity).
    var capacity: Int
    let maxArmies: Int
    var showNumber: Bool = true

    /// Pips read well up to ~10. Beyond that (assault, starbase) the dots get
    /// too small to count at a glance — fall back to a bar with numeric label.
    private var usePips: Bool { maxArmies <= 10 }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "person.3.fill")
                .font(.caption)
                .symbolVariant(.fill)
                .foregroundStyle(.white)
                .frame(width: StatusLayout.iconWidth, alignment: .trailing)

            if usePips {
                HStack(spacing: 4) {
                    ForEach(Array(ShipStatusReadout.pips(armies: armies, capacity: capacity,
                                                         shipMax: Swift.max(maxArmies, 1)).enumerated()),
                            id: \.offset) { _, pip in
                        PipView(pip: pip)
                    }
                }
                .frame(width: StatusLayout.barWidth, alignment: .leading)
            } else {
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12))
                    // The room earned so far, as an outline.
                    Capsule()
                        .strokeBorder(Color.white.opacity(0.8), lineWidth: 1.5)
                        .frame(width: StatusLayout.barWidth * fraction(Swift.max(capacity, armies)))
                    Capsule()
                        .fill(Color.white)
                        .frame(width: StatusLayout.barWidth * fraction(armies))
                }
                .frame(width: StatusLayout.barWidth, height: StatusLayout.primaryBar)
            }

            Text(ShipStatusReadout.armiesText(armies: armies, capacity: capacity))
                .font(.caption.monospacedDigit())
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(.white.opacity(showNumber ? 0.85 : 0))
                .frame(minWidth: StatusLayout.labelWidth, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Armies")
        .accessibilityValue(ShipStatusReadout.armiesAccessibility(armies: armies, capacity: capacity,
                                                                  shipMax: maxArmies))
    }

    private func fraction(_ count: Int) -> Double {
        ShipStatusReadout.fraction(count, of: maxArmies)
    }
}

/// One army pip: a filled dot, a ring, or a faint dot.
private struct PipView: View {
    let pip: ShipStatusReadout.Pip
    private let size: CGFloat = 8

    var body: some View {
        switch pip {
        case .carried:
            Circle().fill(Color.white).frame(width: size, height: size)
        case .room:
            Circle().strokeBorder(Color.white.opacity(0.85), lineWidth: 1.5).frame(width: size, height: size)
        case .locked:
            Circle().fill(Color.white.opacity(0.18)).frame(width: size * 0.75, height: size * 0.75)
                .frame(width: size, height: size)
        }
    }
}

// MARK: - Single row

struct StatusBar: View {
    let icon: String
    let value: Int
    let max: Int
    var inverted: Bool = false
    var fillColor: Color? = nil  // overrides green/yellow/red gradient when set
    var display: String? = nil  // overrides "\(value)" in the trailing label
    var showNumber: Bool = true
    /// Shows this class's silhouette in place of the symbol.
    var ship: ShipType?
    var team: Team = .federation
    var height: CGFloat = StatusLayout.primaryBar
    /// Marks the row as heat: a thermometer beside the icon.
    var heat: Bool = false
    var accessibilityLabel: String = ""
    var accessibilityValue: String = ""

    private var fraction: Double {
        ShipStatusReadout.fraction(value, of: max)
    }

    private var barColor: Color {
        fillColor ?? statusColor(fraction: fraction, inverted: inverted)
    }

    var body: some View {
        HStack(spacing: 8) {
            Group {
                if let ship {
                    ShipSilhouetteShape(silhouette: ShipSilhouette(ship), tint: ShipTint(team))
                        .fill(.white)
                        .frame(width: 18, height: 18)
                } else if heat {
                    // The thermometer says "heat"; the small glyph says whose.
                    HStack(spacing: 1) {
                        Image(systemName: icon)
                            .font(.caption2)
                            .imageScale(.small)
                        Image(systemName: "thermometer.medium")
                            .font(.caption)
                    }
                } else {
                    Image(systemName: icon)
                        .font(.caption)
                        .symbolVariant(.fill)
                }
            }
            .foregroundStyle(.white)
            .frame(width: StatusLayout.iconWidth, alignment: .trailing)

            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12))
                Capsule()
                    .fill(barColor)
                    .frame(width: StatusLayout.barWidth * fraction)
            }
            .frame(width: StatusLayout.barWidth, height: height)
            // Rows keep the same height, so thinner bars don't bunch up.
            .frame(height: StatusLayout.primaryBar)

            // Always reserve label width even when hidden so all rows align
            // on the right edge — the alternative is jagged column endings.
            Text(display ?? "\(value)")
                .font(.caption.monospacedDigit())
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(.white.opacity(showNumber ? 0.85 : 0))
                .frame(minWidth: StatusLayout.labelWidth, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(accessibilityValue.isEmpty ? (display ?? "\(value) of \(max)") : accessibilityValue)
    }
}

// MARK: - Color mapping

/// Smooth red → yellow → green interpolation in HSV. `fraction` is in [0, 1].
/// `inverted = true` makes "low value = good" (e.g. damage, temperature).
func statusColor(fraction: Double, inverted: Bool = false) -> Color {
    let f = inverted ? (1.0 - fraction) : fraction
    let clamped = Swift.min(1.0, Swift.max(0.0, f))
    // Red (hue 0.0) → Yellow (~0.15) → Green (~0.33). Linear hue lerp passes
    // through orange/yellow naturally. Slightly elevated brightness so the
    // colors hold up against the material background.
    let hue = 0.33 * clamped
    return Color(hue: hue, saturation: 0.85, brightness: 0.92)
}

// MARK: - Preview

/// Mimics the busy tactical-view backdrop the overlay sits over in production —
/// solid black is misleadingly friendly during design review.
private struct PreviewBackdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.05, green: 0.06, blue: 0.10),
                         Color(red: 0.10, green: 0.04, blue: 0.18)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            ForEach(0..<60, id: \.self) { i in
                Circle()
                    .fill(.white.opacity(Double.random(in: 0.2...0.9)))
                    .frame(width: CGFloat.random(in: 1...3))
                    .position(
                        x: CGFloat((i * 37) % 320),
                        y: CGFloat((i * 53) % 240)
                    )
            }
            Circle()
                .fill(RadialGradient(colors: [.orange, .red.opacity(0)],
                                      center: .center, startRadius: 0, endRadius: 60))
                .frame(width: 120, height: 120)
                .offset(x: 60, y: 30)
        }
    }
}

#Preview("Healthy") {
    StatusBars(
        shield: 100, maxShield: 100,
        damage: 0, maxDamage: 100,
        armies: 0, maxArmies: 10,
        weaponsTemp: 200, maxWeaponsTemp: 1000,
        engineTemp: 150, maxEngineTemp: 1000
    )
    .padding()
    .background(PreviewBackdrop())
}

#Preview("Mid-fight") {
    StatusBars(
        shield: 55, maxShield: 100,
        damage: 35, maxDamage: 100,
        fuel: 6100, maxFuel: 10000,
        speed: 4, maxSpeed: 9,
        kills: 2.5,
        armies: 4, maxArmies: 10,
        weaponsTemp: 600, maxWeaponsTemp: 1000,
        engineTemp: 450, maxEngineTemp: 1000
    )
    .padding()
    .background(PreviewBackdrop())
}

#Preview("Critical") {
    StatusBars(
        shield: 12, maxShield: 100,
        damage: 85, maxDamage: 100,
        fuel: 900, maxFuel: 10000,
        speed: 9, maxSpeed: 9,
        kills: 6,
        armies: 10, maxArmies: 10,
        weaponsTemp: 920, maxWeaponsTemp: 1000,
        engineTemp: 870, maxEngineTemp: 1000
    )
    .padding()
    .background(PreviewBackdrop())
}

#Preview("Shields Down") {
    StatusBars(
        shield: 100, maxShield: 100,
        shieldsUp: false,
        damage: 30, maxDamage: 100,
        armies: 3, maxArmies: 10,
        weaponsTemp: 350, maxWeaponsTemp: 1000,
        engineTemp: 250, maxEngineTemp: 1000
    )
    .padding()
    .background(PreviewBackdrop())
}

#Preview("Battleship, 1.4 kills") {
    StatusBars(
        shield: 130, maxShield: 130,
        damage: 20, maxDamage: 130,
        fuel: 9800, maxFuel: 14000,
        speed: 6, maxSpeed: 8,
        kills: 1.4,
        armies: 1, maxArmies: 6,
        weaponsTemp: 300, maxWeaponsTemp: 1000,
        engineTemp: 200, maxEngineTemp: 1000,
        ship: .battleship
    )
    .padding()
    .background(PreviewBackdrop())
}

#Preview("Assault, 3 kills") {
    StatusBars(
        shield: 80, maxShield: 80,
        damage: 40, maxDamage: 200,
        fuel: 4200, maxFuel: 6000,
        speed: 8, maxSpeed: 8,
        kills: 3.25,
        armies: 5, maxArmies: 20,
        weaponsTemp: 100, maxWeaponsTemp: 1000,
        engineTemp: 600, maxEngineTemp: 1000,
        ship: .assault
    )
    .padding()
    .background(PreviewBackdrop())
}

#Preview("Starbase (high army cap)") {
    StatusBars(
        shield: 480, maxShield: 500,
        damage: 120, maxDamage: 600,
        fuel: 52000, maxFuel: 60000,
        speed: 2, maxSpeed: 2,
        kills: 12.5,
        armies: 18, maxArmies: 25,
        weaponsTemp: 500, maxWeaponsTemp: 1000,
        engineTemp: 400, maxEngineTemp: 1000
    )
    .padding()
    .background(PreviewBackdrop())
}

#Preview("Split: condition and flight") {
    HStack(alignment: .top) {
        StatusBars(
            shield: 55, maxShield: 100,
            damage: 35, maxDamage: 100,
            fuel: 6100, maxFuel: 10000,
            armies: 4, maxArmies: 10,
            weaponsTemp: 600, maxWeaponsTemp: 1000,
            engineTemp: 450, maxEngineTemp: 1000,
            section: .condition
        )
        Spacer()
        StatusBars(
            shield: 55, maxShield: 100,
            damage: 35, maxDamage: 100,
            speed: 4, maxSpeed: 9,
            kills: 2.5,
            armies: 4, maxArmies: 10,
            weaponsTemp: 600, maxWeaponsTemp: 1000,
            engineTemp: 450, maxEngineTemp: 1000,
            section: .flight
        )
    }
    .padding()
    .background(PreviewBackdrop())
}

#Preview("No numbers") {
    StatusBars(
        shield: 70, maxShield: 100,
        damage: 20, maxDamage: 100,
        armies: 6, maxArmies: 10,
        weaponsTemp: 400, maxWeaponsTemp: 1000,
        engineTemp: 300, maxEngineTemp: 1000,
        showNumbers: false
    )
    .padding()
    .background(PreviewBackdrop())
}
