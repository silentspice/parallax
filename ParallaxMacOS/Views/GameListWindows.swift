//
//  GameListWindows.swift
//  Parallax
//
//  The planet list (P) and the rank list (U) in windows of their own, and
//  the L, P and U keys that show and hide the lists (SSS-350, SSS-351).
//  Like the Galactic Map and Messages windows (SSS-291), each can sit on a
//  second display. Neither keeps the keyboard: a key typed in one goes to
//  the game window, so it still flies the ship.
//

import SwiftUI
import AppKit
import NetrekProtocol

/// Which list windows are open, for the Window menu's item names.
@MainActor
final class GameListWindowState: ObservableObject {
    static let shared = GameListWindowState()
    @Published var planetList = false
    @Published var rankList = false

    func isOpen(_ list: GameList) -> Bool {
        switch list {
        case .players: return PlayerListVisibility.isShown()
        case .planets: return planetList
        case .ranks: return rankList
        }
    }

    static func windowID(_ list: GameList) -> String? {
        switch list {
        case .players: return nil   // part of the chat panel, not a window
        case .planets: return PlanetListWindowView.windowID
        case .ranks: return RankListWindowView.windowID
        }
    }
}

/// The game window, so a list window can hand the keyboard back to it.
@MainActor
enum GameWindowRef {
    static weak var window: NSWindow?

    /// The game window takes the keyboard again, without coming to the
    /// front, so the list stays in view.
    static func takeKeys() {
        guard let window, window.isVisible, !window.isKeyWindow else { return }
        window.makeKey()
    }
}

// MARK: - Opening and closing

extension View {
    /// The game window: notes itself, and shows or hides a list when L, P
    /// or U is pressed.
    func gameListKeys() -> some View {
        modifier(GameListKeys())
    }
}

private struct GameListKeys: ViewModifier {
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow

    func body(content: Content) -> some View {
        content
            .background(WindowNoter { GameWindowRef.window = $0 })
            .onReceive(NotificationCenter.default.publisher(for: .gameListRequested)) { note in
                guard let list = note.object as? GameList else { return }
                GameListToggle.toggle(list, openWindow: openWindow, dismissWindow: dismissWindow)
            }
    }
}

/// Shows or hides a list, from a key or the Window menu.
@MainActor
enum GameListToggle {
    static func toggle(_ list: GameList, openWindow: OpenWindowAction, dismissWindow: DismissWindowAction) {
        guard let id = GameListWindowState.windowID(list) else {
            PlayerListVisibility.toggle()
            return
        }
        if GameListWindowState.shared.isOpen(list) {
            dismissWindow(id: id)
        } else {
            openWindow(id: id)
            // A new window takes the keyboard; give it back to the game.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { GameWindowRef.takeKeys() }
        }
    }
}

// MARK: - Keys typed in a list window fly the ship

/// Sits in a list window: keys typed there go to the game window, and the
/// window keeps the frame it was left at. Command keys stay, so Command-W
/// still closes the list.
private struct ListWindowSupport: NSViewRepresentable {
    let autosaveName: String

    func makeNSView(context: Context) -> NSView {
        let view = ListWindowSupportView()
        view.autosaveName = autosaveName
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class ListWindowSupportView: NSView {
        var autosaveName = ""
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard let window else { return }
            if window.frameAutosaveName.isEmpty { window.setFrameAutosaveName(autosaveName) }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak window] event in
                guard let window, event.window === window,
                      !event.modifierFlags.contains(.command) else { return event }
                guard let game = GameWindowRef.window, game.isVisible, game !== window else { return event }
                game.makeKey()
                game.sendEvent(event)
                return nil
            }
        }

        deinit {
            if let monitor { NSEvent.removeMonitor(monitor) }
        }
    }
}

/// Reports the window a view is in.
private struct WindowNoter: NSViewRepresentable {
    let noted: @MainActor (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NoterView()
        view.noted = noted
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class NoterView: NSView {
        var noted: (@MainActor (NSWindow) -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            MainActor.assumeIsolated { noted?(window) }
        }
    }
}

// MARK: - Planet list (P)

struct PlanetListWindowView: View {
    static let windowID = "planet-list"

    @EnvironmentObject private var gameStateManager: GameStateManager
    @ObservedObject private var updateCounter = Universe.universe.seconds
    @State private var sortOrder = [KeyPathComparator(\PlanetListRow.name)]

    private var rows: [PlanetListRow] {
        let universe = Universe.universe
        let myTeam = universe.players[safe: universe.me]?.team ?? .independent
        return universe.planets.map { PlanetListRow(planet: $0, myTeam: myTeam) }.sorted(using: sortOrder)
    }

    var body: some View {
        // Read so the list refreshes once a second with the game.
        let _ = updateCounter.count
        Table(rows, sortOrder: $sortOrder) {
            TableColumn("Planet", value: \.name) { row in
                Text(row.name).foregroundColor(color(row))
            }
            .width(min: 110, ideal: 130)
            TableColumn("Owner", value: \.ownerSortValue) { row in
                Text(row.ownerName).foregroundColor(color(row))
            }
            .width(min: 70, ideal: 90)
            TableColumn("Armies", value: \.armySortValue) { row in
                Text(row.armies.map(String.init) ?? "").foregroundColor(color(row)).monospacedDigit()
            }
            .width(min: 50, ideal: 60)
            TableColumn("Resources") { row in
                Text(row.resources).foregroundColor(color(row))
            }
            .width(min: 120, ideal: 160)
            TableColumn("Scanned by") { row in
                Text(row.scannedByLetters).foregroundColor(.secondary)
            }
            .width(min: 70, ideal: 90)
        }
        .overlay {
            if gameStateManager.gameState != .gameActive {
                Text("Join a game to see the planets").foregroundColor(.secondary)
            }
        }
        .frame(minWidth: 460, minHeight: 300)
        .background(ListWindowSupport(autosaveName: "ParallaxPlanetList"))
        .onAppear { GameListWindowState.shared.planetList = true }
        .onDisappear {
            GameListWindowState.shared.planetList = false
            GameWindowRef.takeKeys()
        }
    }

    private func color(_ row: PlanetListRow) -> Color {
        row.known ? NetrekMath.color(team: row.owner) : .secondary
    }
}

// MARK: - Rank list (U)

struct RankListWindowView: View {
    static let windowID = "rank-list"

    @ObservedObject private var updateCounter = Universe.universe.seconds

    var body: some View {
        let _ = updateCounter.count
        let universe = Universe.universe
        let me = universe.players[safe: universe.me]
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Grid(alignment: .trailingFirstTextBaseline, horizontalSpacing: 20, verticalSpacing: 6) {
                    GridRow {
                        Text("Rank").gridColumnAlignment(.leading)
                        Text("Hours")
                        Text("Ratings")
                        Text("DI")
                        Text("").gridColumnAlignment(.leading)
                    }
                    .fontWeight(.semibold)
                    Divider().gridCellUnsizedAxes(.horizontal)
                    ForEach(RankTable.rows) { row in
                        let mine = me?.rank == row.rank
                        GridRow {
                            Text(row.rank.description)
                            Text(row.hours, format: .number.precision(.fractionLength(0)))
                            Text(row.ratings, format: .number.precision(.fractionLength(2)))
                            Text(row.di, format: .number.precision(.fractionLength(2)))
                            Text(mine ? "Your rank" : "")
                        }
                        .monospacedDigit()
                        .fontWeight(mine ? .bold : .regular)
                        .foregroundColor(mine ? BrandColors.cyan : .primary)
                    }
                }
                if let me {
                    Text("Your tournament hours: \(RankTable.hoursPlayed(tournamentTicks: me.tournamentTicks), format: .number.precision(.fractionLength(2)))")
                        .monospacedDigit()
                }
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(RankTable.explanation, id: \.self) { line in
                        Text(line)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minWidth: 460, minHeight: 360)
        .background(ListWindowSupport(autosaveName: "ParallaxRankList"))
        .onAppear { GameListWindowState.shared.rankList = true }
        .onDisappear {
            GameListWindowState.shared.rankList = false
            GameWindowRef.takeKeys()
        }
    }
}
