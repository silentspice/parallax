//
//  TacticalZoom.swift
//  Parallax
//
//  How much space the iPad and Apple TV tactical map shows (SSS-325).
//
//  The map used to show 3,000 game units across any view, so a 13-inch
//  iPad drew the same patch of space as an iPad mini, only stretched:
//  ships, torpedoes and lasers were small and most of the screen black.
//  Now the scale comes from the view's size alone, never from the device:
//  the shorter side shows the server's view box (2,000 units) at
//  `boxFillingShortSide` points and less of it as the view grows, by the
//  square root of how much bigger it is. So a ship is drawn a little more
//  than in step with the view, the patch shown shrinks slowly on larger
//  views, and nothing jumps at any size.
//
//  Two limits:
//  - Never past the classic server's view box across the shorter side
//    (`ServerViewBox`, SSS-293): beyond it a public server sends no enemy
//    weapons, so zooming out further would only show empty space.
//  - Never more than today's 3,000 units across, so smaller views (an
//    iPad mini, Apple TV) look as they did.
//
//  The Mac's tactical window keeps its own rule
//  (`GameWindowLayout.tacticalVisualWidth`, SSS-291).
//

import CoreGraphics

enum TacticalZoom {
    /// What every map showed across before SSS-325.
    static let classicVisualWidth: CGFloat = 3000
    /// The server's view box, in game units on a side.
    static var serverBoxSide: CGFloat { 2 * ServerViewBox.halfSide }
    /// The shorter side, in points, that shows exactly the whole view box.
    /// Smaller views stop at the box; larger ones zoom in, smoothly.
    static let boxFillingShortSide: CGFloat = 744
    /// A pinch can zoom in up to this much past the default.
    static let maximumPinch: CGFloat = 3

    /// Game units across the view's width, for a view of `size` points,
    /// after a pinch (`pinch` above 1 zooms in).
    static func visualWidth(for size: CGSize, pinch: CGFloat = 1) -> CGFloat {
        guard size.width > 0, size.height > 0 else { return classicVisualWidth }
        let base = defaultVisualWidth(for: size)
        guard pinch > 0, pinch.isFinite else { return base }
        return min(max(base / pinch, base / maximumPinch), widestVisualWidth(for: size))
    }

    /// The pinch that gives the zoom on screen, so a pinch kept after the
    /// gesture never sits past a limit and the next pinch starts from what
    /// the player sees.
    static func clampedPinch(_ pinch: CGFloat, for size: CGSize) -> CGFloat {
        guard size.width > 0, size.height > 0 else { return 1 }
        return defaultVisualWidth(for: size) / visualWidth(for: size, pinch: pinch)
    }

    /// Without a pinch.
    static func defaultVisualWidth(for size: CGSize) -> CGFloat {
        let shortSide = min(size.width, size.height)
        let shortSpan = min(serverBoxSide * (boxFillingShortSide / shortSide).squareRoot(), serverBoxSide)
        return min(shortSpan * size.width / shortSide, classicVisualWidth)
    }

    /// The furthest out a pinch goes: the view box across the shorter
    /// side, and never more than the classic width.
    static func widestVisualWidth(for size: CGSize) -> CGFloat {
        let shortSide = min(size.width, size.height)
        return min(serverBoxSide * size.width / shortSide, classicVisualWidth)
    }
}
