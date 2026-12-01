//
//  ShipSilhouettes.swift
//  Parallax
//
//  The ship art (SSS-254): an original top-down ship for every class of
//  every team, drawn in the icon's style (a flat hull, darker panels and a
//  light stripe down the spine) and tinted in the team colour. Each team has
//  its own family of six; the paths are traced
//  from the pictures in design/ships into ShipArtPaths.swift.
//
//  The tactical map never draws these paths per frame. TextureAtlas
//  rasterizes every class in every team colour once, when the renderer
//  starts, and the map draws those textures exactly as it drew the old
//  sprites. The briefing draws the same paths as SwiftUI shapes.
//
//  Every path lives in a unit space from -1 to 1 on both axes, with the
//  nose along +x and the heading line on y = 0. Each ship is mirror
//  symmetric about that line, so flipping the image upside down (Core
//  Graphics draws with y up) never changes it.
//

import SwiftUI
import CoreGraphics
import NetrekProtocol

/// The three layers every silhouette is drawn in, back to front.
enum ShipLayer: CaseIterable {
    /// The body, in the team colour.
    case hull
    /// Darker wing and bay panels.
    case panels
    /// The light stripe down the spine, which shows the heading.
    case stripe
}

/// The ship classes the art draws. The Battlecruiser flies the Cruiser's
/// shape, as it always has in this client.
enum ShipSilhouette: CaseIterable {
    case scout
    case destroyer
    case cruiser
    case battleship
    case assault
    case starbase

    init(_ ship: ShipType) {
        switch ship {
        case .scout: self = .scout
        case .destroyer: self = .destroyer
        case .cruiser, .battlecruiser: self = .cruiser
        case .battleship: self = .battleship
        case .assault: self = .assault
        case .starbase: self = .starbase
        }
    }

    /// The sprite-name code, after the classic two-letter class names.
    var code: String {
        switch self {
        case .scout: return "sc"
        case .destroyer: return "dd"
        case .cruiser: return "ca"
        case .battleship: return "bb"
        case .assault: return "as"
        case .starbase: return "sb"
        }
    }

    /// How much of the player's square the ship fills, so bigger classes
    /// look a little bigger: Scout, Destroyer, Cruiser, Assault, Battleship,
    /// Starbase. The steps are small, because a smaller ship gets hard to
    /// see on the map; the Classic sprites don't shrink at all.
    var classScale: CGFloat {
        switch self {
        case .scout: return 0.88
        case .destroyer: return 0.90
        case .cruiser: return 0.92
        case .assault: return 0.95
        case .battleship: return 0.97
        case .starbase: return 1.0
        }
    }

    /// A Starbase is a station and stays upright. Everything else turns
    /// with its heading.
    var rotatesWithHeading: Bool {
        self != .starbase
    }

    /// The layer's outline for a team, in the unit space (-1...1, nose
    /// along +x). Each team flies its own family of six ships.
    func unitPath(_ layer: ShipLayer, tint: ShipTint) -> CGPath {
        Self.paths[Self.key(tint: tint, silhouette: self, layer: layer)] ?? CGMutablePath()
    }

    private static func key(tint: ShipTint, silhouette: ShipSilhouette, layer: ShipLayer) -> String {
        "\(tint.code)-\(silhouette.code)-\(layer)"
    }

    /// Every path, parsed once from the traced data in ShipArtPaths.swift.
    private static let paths: [String: CGPath] = ShipArtPaths.data.mapValues(path(from:))

    /// Reads the traced path data: M (move), L (line), C (curve) and Z (close)
    /// commands, each followed by its x and y pairs.
    static func path(from data: String) -> CGPath {
        let path = CGMutablePath()
        var command: Character = "M"
        var numbers: [CGFloat] = []
        func flush() {
            let points = stride(from: 0, to: numbers.count - 1, by: 2).map { CGPoint(x: numbers[$0], y: numbers[$0 + 1]) }
            switch command {
            case "M" where points.count == 1: path.move(to: points[0])
            case "L" where points.count == 1: path.addLine(to: points[0])
            case "C" where points.count == 3: path.addCurve(to: points[2], control1: points[0], control2: points[1])
            default: break
            }
            numbers.removeAll(keepingCapacity: true)
        }
        var token = ""
        for character in data + " " {
            if character == " " || "MLCZ".contains(character) {
                if let value = Double(token) { numbers.append(CGFloat(value)) }
                token = ""
                guard character != " " else { continue }
                flush()
                command = character
                if character == "Z" { path.closeSubpath() }
            } else {
                token.append(character)
            }
        }
        flush()
        return path
    }
}

// MARK: - Team colours

/// The classic Netrek team colours for the ships: yellow Federation, red
/// Roman, green Kazari, cyan Orion and grey Independent (and Ogg).
enum ShipTint: CaseIterable {
    case federation
    case roman
    case kazari
    case orion
    case independent

    init(_ team: Team) {
        switch team {
        case .federation: self = .federation
        case .roman: self = .roman
        case .kazari: self = .kazari
        case .orion: self = .orion
        case .independent, .ogg: self = .independent
        }
    }

    /// The sprite-name code.
    var code: String {
        switch self {
        case .federation: return "fed"
        case .roman: return "rom"
        case .kazari: return "kaz"
        case .orion: return "ori"
        case .independent: return "ind"
        }
    }

    /// The hull colour as red, green and blue from 0 to 1.
    var rgb: (red: CGFloat, green: CGFloat, blue: CGFloat) {
        switch self {
        case .federation: return (1.00, 0.86, 0.24)
        case .roman: return (1.00, 0.33, 0.30)
        case .kazari: return (0.30, 0.90, 0.40)
        case .orion: return (0.25, 0.83, 1.00)
        case .independent: return (0.70, 0.73, 0.78)
        }
    }

    /// The layer's colour: the hull in the team colour, the panels darker,
    /// the stripe close to white, as in the icon.
    func rgb(for layer: ShipLayer) -> (red: CGFloat, green: CGFloat, blue: CGFloat) {
        let base = rgb
        switch layer {
        case .hull:
            return base
        case .panels:
            return (base.red * 0.55, base.green * 0.55, base.blue * 0.55)
        case .stripe:
            let lift = { (value: CGFloat) in value + (1 - value) * 0.8 }
            return (lift(base.red), lift(base.green), lift(base.blue))
        }
    }

    func color(for layer: ShipLayer = .hull) -> Color {
        let value = rgb(for: layer)
        return Color(red: value.red, green: value.green, blue: value.blue)
    }

    func cgColor(for layer: ShipLayer = .hull, alpha: CGFloat = 1) -> CGColor {
        let value = rgb(for: layer)
        return CGColor(srgbRed: value.red, green: value.green, blue: value.blue, alpha: alpha)
    }
}

// MARK: - Sprites

/// The tactical map's ship textures, rasterized once from the silhouettes.
enum ShipSprite {
    /// The rasterized sprite's width and height in pixels. A ship on a 4K
    /// Apple TV is about 100 pixels across, so this stays sharp everywhere.
    static let pixelSize = 160

    /// Room left round the ship for its glow, as a share of the square.
    static let glowMargin: CGFloat = 0.06

    /// The texture-atlas key for a colour and class, the ShipArtKey every
    /// art set uses.
    static func name(tint: ShipTint, silhouette: ShipSilhouette) -> String {
        ShipArtKey.name(teamCode: tint.code, classCode: silhouette.code)
    }

    /// Every sprite the atlas holds: five colours times six classes.
    static var all: [(name: String, tint: ShipTint, silhouette: ShipSilhouette)] {
        ShipTint.allCases.flatMap { tint in
            ShipSilhouette.allCases.map { (name(tint: tint, silhouette: $0), tint, $0) }
        }
    }

    /// Where the unit space lands in a square of the given side, at the
    /// class's size and leaving the glow margin.
    static func transform(side: CGFloat, silhouette: ShipSilhouette, atClassSize: Bool = true) -> CGAffineTransform {
        let scale = (atClassSize ? silhouette.classScale : 1) * (1 - 2 * glowMargin) * side / 2
        return CGAffineTransform(translationX: side / 2, y: side / 2).scaledBy(x: scale, y: scale)
    }

    /// Draws a ship, nose along +x, into a context whose drawing square is
    /// `side` points across, starting at the origin.
    static func draw(_ silhouette: ShipSilhouette, tint: ShipTint, in context: CGContext, side: CGFloat,
                     atClassSize: Bool = true) {
        var transform = Self.transform(side: side, silhouette: silhouette, atClassSize: atClassSize)
        context.saveGState()
        for layer in ShipLayer.allCases {
            guard let path = silhouette.unitPath(layer, tint: tint).copy(using: &transform) else { continue }
            if layer == .hull {
                // The icon's soft glow, baked in so it costs nothing per frame.
                context.saveGState()
                context.setShadow(offset: .zero, blur: side * 0.05, color: tint.cgColor(alpha: 0.7))
                context.addPath(path)
                context.setFillColor(tint.cgColor(for: layer))
                context.fillPath()
                context.restoreGState()
            } else {
                context.addPath(path)
                context.setFillColor(tint.cgColor(for: layer))
                context.fillPath()
            }
        }
        context.restoreGState()
    }

    /// One ship as a square image, for the texture atlas.
    static func image(_ silhouette: ShipSilhouette, tint: ShipTint, pixels: Int = pixelSize) -> CGImage? {
        let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                                      bytesPerRow: pixels * 4, space: CGColorSpace(name: CGColorSpace.sRGB)
                                        ?? CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: bitmapInfo) else { return nil }
        context.setShouldAntialias(true)
        draw(silhouette, tint: tint, in: context, side: CGFloat(pixels))
        return context.makeImage()
    }
}

// MARK: - SwiftUI

/// One layer of a ship silhouette as a SwiftUI shape, nose along +x.
struct ShipSilhouetteShape: Shape {
    let silhouette: ShipSilhouette
    let tint: ShipTint
    var layer: ShipLayer = .hull
    /// Off for labels such as the briefing's, where every class should be
    /// easy to see. On to show the size difference.
    var atClassSize = false

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        var transform = ShipSprite.transform(side: side, silhouette: silhouette, atClassSize: atClassSize)
            .concatenating(CGAffineTransform(translationX: rect.midX - side / 2, y: rect.midY - side / 2))
        guard let path = silhouette.unitPath(layer, tint: tint).copy(using: &transform) else { return Path() }
        return Path(path)
    }
}

/// A ship class in its team's colours, drawn from the same shapes as the
/// tactical map's sprites.
struct ShipSilhouetteView: View {
    let ship: ShipType
    let team: Team
    var atClassSize = false

    var body: some View {
        let silhouette = ShipSilhouette(ship)
        let tint = ShipTint(team)
        ZStack {
            ForEach(ShipLayer.allCases, id: \.self) { layer in
                ShipSilhouetteShape(silhouette: silhouette, tint: tint, layer: layer, atClassSize: atClassSize)
                    .fill(tint.color(for: layer))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

// MARK: - Art set

/// The Parallax ship art for the game map: every class in every team
/// colour, rasterized once when the atlas is built. Only ShipArtSet names
/// this type, so the art can move to its own package.
struct ParallaxShipArt: ShipArtProvider {
    func sprites() -> [(key: String, image: CGImage?)] {
        ShipSprite.all.map { sprite in
            (key: sprite.name, image: ShipSprite.image(sprite.silhouette, tint: sprite.tint))
        }
    }

    /// A Starbase stays upright.
    func rotatesWithHeading(_ ship: ShipType) -> Bool {
        ShipSilhouette(ship).rotatesWithHeading
    }
}
