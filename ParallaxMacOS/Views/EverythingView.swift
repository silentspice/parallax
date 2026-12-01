//
//  EverythingView.swift
//  Parallax
//
//  Created by Darrell Root on 3/4/22.
//  Copyright © 2022 Darrell Root. All rights reserved.
//

import SwiftUI
import NetrekProtocol

struct EverythingView: View {
    @ObservedObject var help: Help
    @ObservedObject var universe = Universe.universe
    @ObservedObject var preferencesController: PreferencesController
    @FocusState var textFieldFocused
    /// Where the player last dragged the divider above the chat.
    @AppStorage("macChatHeight") private var requestedChatHeight = Double(GameWindowLayout.defaultChatHeight)
    @State private var chatHeightAtDragStart: CGFloat?
    /// The galactic map and the chat can move to their own windows (Window menu).
    @ObservedObject private var panels = DetachedPanels.shared
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        GeometryReader { geo in
            let layout = GameWindowLayout(window: geo.size, requestedChatHeight: CGFloat(requestedChatHeight),
                                          maps: panels.galacticMap ? 1 : 2, chat: !panels.messages)
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    TacticalView(help: help, preferencesController: preferencesController)
                        .frame(width: layout.tacticalSize.width, height: layout.tacticalSize.height)
                        // The short side keeps the classic scale and the long
                        // side shows more; the map, aiming and markers all
                        // read the zoom from visualWidth.
                        .onChange(of: layout.tacticalSize, initial: true) { _, size in
                            Universe.universe.visualWidth = GameWindowLayout.tacticalVisualWidth(for: size)
                        }
                        .border(universe.players[Universe.universe.me].alertCondition.color.opacity(0.5), width: 10)
                        // Two panels, so neither corner is crowded: the
                        // ship's condition left, what it is doing right.
                        .overlay(alignment: .topLeading) {
                            ShipStatusOverlay(me: universe.players[Universe.universe.me], section: .condition)
                                .padding(18)
                        }
                        .overlay(alignment: .topTrailing) {
                            ShipStatusOverlay(me: universe.players[Universe.universe.me], section: .flight)
                                .padding(18)
                        }
                        // Clear of the objective box above and the 10 point border.
                        .overlay { ObjectiveMarkerOverlay(insets: EdgeInsets(top: 100, leading: 10, bottom: 10, trailing: 10)) }
                        .overlay(alignment: .top) { MissionObjectiveOverlay() }
                        // Why the last ship died online (SSS-310).
                        .overlay { LastDeathOverlay() }
                        .overlay(alignment: .bottom) { TutorialPromptOverlay().padding(.bottom, 24) }
                        // Hold RT on a game controller (SSS-21).
                        .overlay { RadialMenuView() }
                        // Refit at the home planet (SSS-288).
                        .overlay { RefitPickerView() }
                        .onTapGesture {
                            textFieldFocused = false
                        }
                        .clipped()

                    if !panels.galacticMap {
                        StrategicView()
                            .frame(width: layout.mapSide, height: layout.mapSide)
                            .border(universe.players[Universe.universe.me].alertCondition.color.opacity(0.5), width: 10)
                            .onTapGesture {
                                textFieldFocused = false
                            }
                            .clipped()
                    }
                }
                .frame(width: geo.size.width, height: layout.mapRowHeight)
                .background(Color.black)

                if !panels.messages {
                    chatDivider(layout: layout)

                    CommunicationsView(textFieldFocused: _textFieldFocused)
                        .frame(width: geo.size.width, height: layout.chatHeight)
                        .border(universe.players[Universe.universe.me].alertCondition.color.opacity(0.5), width: 3)
                        .clipped()
                }
            }
            .overlay { MissionBannerOverlay() }
        }
        .frame(minWidth: GameWindowLayout.minimumWindowSize(maps: panels.galacticMap ? 1 : 2, chat: !panels.messages).width,
               minHeight: GameWindowLayout.minimumWindowSize(maps: panels.galacticMap ? 1 : 2, chat: !panels.messages).height)
        // h opens Help > Keyboard Controls, or closes it, as COW's h (SSS-356).
        // The game window keeps the keys, as with the menu item.
        .onReceive(NotificationCenter.default.publisher(for: .keyboardControlsRequested)) { _ in
            if KeyboardControlsWindowView.isOpen {
                dismissWindow(id: KeyboardControlsWindowView.windowID)
            } else {
                let gameWindow = NSApp.keyWindow
                openWindow(id: KeyboardControlsWindowView.windowID)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    if let gameWindow, gameWindow.isVisible { gameWindow.makeKey() }
                }
            }
        }
        #if DEBUG
        // Screenshots: -openKeyboardControls opens Help > Keyboard Controls
        // over the game, as the menu item does.
        .onAppear {
            if ProcessInfo.processInfo.arguments.contains("-openKeyboardControls") {
                openWindow(id: KeyboardControlsWindowView.windowID)
            }
        }
        #endif
    }

    /// Drag it up for more chat and smaller maps (SSS-291).
    private func chatDivider(layout: GameWindowLayout) -> some View {
        ZStack {
            Rectangle().fill(Color(white: 0.12))
            Capsule().fill(Color(white: 0.4)).frame(width: 40, height: 2)
        }
        .frame(height: GameWindowLayout.dividerHeight)
        .contentShape(Rectangle())
        .pointerStyle(.rowResize)
        .gesture(
            DragGesture(minimumDistance: 1)
                .onChanged { drag in
                    let start = chatHeightAtDragStart ?? layout.chatHeight
                    chatHeightAtDragStart = start
                    requestedChatHeight = Double(layout.clampedChatHeight(start - drag.translation.height))
                }
                .onEnded { _ in chatHeightAtDragStart = nil }
        )
        .accessibilityLabel("Resize the chat")
    }
}

/// How the Mac game window shares its space (SSS-291). The two square maps
/// were sized from the width alone, so on a wide screen they grew taller
/// than the window and pushed the chat off the bottom. Now the maps take
/// what the chat leaves, and the chat keeps any height the maps can't use.
/// The galactic map stays square; the tactical map takes the rest of the
/// row, any shape.
struct GameWindowLayout {
    /// The maps' own views don't draw smaller than this.
    static let minimumMapSide: CGFloat = 500
    static let minimumChatHeight: CGFloat = 160
    static let defaultChatHeight: CGFloat = 220
    static let dividerHeight: CGFloat = 6
    /// The chat panel's statistics row needs this much width.
    static let minimumChatWidth: CGFloat = 1000

    /// The smallest game window for what it holds: one or two maps, with or
    /// without the chat.
    static func minimumWindowSize(maps: Int = 2, chat: Bool = true) -> CGSize {
        let mapsWidth = CGFloat(max(maps, 1)) * minimumMapSide
        let width = chat ? max(mapsWidth, minimumChatWidth) : mapsWidth
        let height = minimumMapSide + (chat ? dividerHeight + minimumChatHeight : 0)
        // The Play menu card (760 x 600) shows in this window too.
        return CGSize(width: max(width, 800), height: max(height, 666))
    }

    /// The tactical map's span across its shorter side: Universe's default zoom.
    static let classicVisualWidth: CGFloat = 3000

    let window: CGSize
    /// The galactic map's side, while it is in this window.
    let mapSide: CGFloat
    let mapRowHeight: CGFloat
    let tacticalSize: CGSize
    let chatHeight: CGFloat

    /// The span across the tactical map's width that keeps its shorter side
    /// at the classic scale, so a wide window shows more to the sides and
    /// nothing gets smaller.
    static func tacticalVisualWidth(for size: CGSize) -> CGFloat {
        guard size.width > 0, size.height > 0 else { return classicVisualWidth }
        return classicVisualWidth * max(size.width / size.height, 1)
    }

    /// `maps` is 1 while the galactic map has its own window, and `chat`
    /// false while the chat has its own; then the maps take the full height.
    init(window: CGSize, requestedChatHeight: CGFloat, maps: Int = 2, chat: Bool = true) {
        self.window = window
        let chatSpace = chat ? Self.dividerHeight + max(requestedChatHeight, Self.minimumChatHeight) : 0
        if maps >= 2 {
            // The square galactic map limits the row: half the width at most.
            mapSide = max(min(window.width / 2, window.height - chatSpace), Self.minimumMapSide)
            mapRowHeight = mapSide
            tacticalSize = CGSize(width: window.width - mapSide, height: mapRowHeight)
        } else {
            mapRowHeight = max(window.height - chatSpace, Self.minimumMapSide)
            mapSide = mapRowHeight
            tacticalSize = CGSize(width: window.width, height: mapRowHeight)
        }
        // The chat keeps any height the map row can't use.
        chatHeight = chat ? max(window.height - Self.dividerHeight - mapRowHeight, Self.minimumChatHeight) : 0
    }

    /// A dragged chat height, kept where both the maps and the chat still fit.
    func clampedChatHeight(_ height: CGFloat) -> CGFloat {
        let most = max(window.height - Self.dividerHeight - Self.minimumMapSide, Self.minimumChatHeight)
        return min(max(height, Self.minimumChatHeight), most)
    }
}


// MARK: - The galactic map and the chat in their own windows (SSS-291), so a
// player can put them on a second display and give the tactical map the
// whole game window.

/// Which panels are in their own windows. The game window reads it to drop
/// its copies, and the Window menu to name its items.
@MainActor
final class DetachedPanels: ObservableObject {
    static let shared = DetachedPanels()
    @Published var galacticMap = false
    @Published var messages = false
}

struct GalacticMapWindowView: View {
    static let windowID = "galactic-map"

    @ObservedObject var universe = Universe.universe

    var body: some View {
        GeometryReader { geo in
            // The map stays square, centred in whatever shape the window is.
            let side = min(geo.size.width, geo.size.height)
            StrategicView()
                .frame(width: side, height: side)
                .border(universe.players[universe.me].alertCondition.color.opacity(0.5), width: 10)
                .clipped()
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .background(Color.black)
        .frame(minWidth: GameWindowLayout.minimumMapSide, minHeight: GameWindowLayout.minimumMapSide)
        .onAppear { DetachedPanels.shared.galacticMap = true }
        .onDisappear { DetachedPanels.shared.galacticMap = false }
    }
}

/// Help > Keyboard Controls: the keys and buttons in use now, in a window of
/// their own so it stays up during a game (SSS-312).
struct KeyboardControlsWindowView: View {
    static let windowID = "keyboard-controls"
    /// Whether the window is up, so h can close it (SSS-356).
    static var isOpen = false

    @ObservedObject var keymapController: KeymapController

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("These are the keys and mouse buttons you have now, including any you changed in Preferences.")
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                // One grid for every group, so the key column is one width.
                Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 6) {
                    ForEach(KeyboardControlsList.groups(keymap: keymapController.keymap), id: \.kind) { group in
                        GridRow {
                            Text(group.kind.title)
                                .font(.title3)
                                .fontWeight(.semibold)
                                .padding(.top, 14)
                                .gridCellColumns(2)
                        }
                        ForEach(group.rows, id: \.self) { row in
                            GridRow {
                                Text(row.input)
                                    .fontWeight(.semibold)
                                    .fixedSize()
                                Text(row.action)
                                    .foregroundColor(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .defaultScrollAnchor(Self.startAnchor)
        .frame(minWidth: 420, minHeight: 360)
        .onAppear { Self.isOpen = true }
        .onDisappear { Self.isOpen = false }
    }

    /// The top, or for screenshots of the later groups the bottom
    /// (-openKeyboardControls bottom, Debug builds).
    private static var startAnchor: UnitPoint {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if let flag = arguments.firstIndex(of: "-openKeyboardControls"), arguments.indices.contains(flag + 1),
           arguments[flag + 1] == "bottom" {
            return .bottom
        }
        #endif
        return .top
    }
}

struct MessagesWindowView: View {
    static let windowID = "messages"

    @FocusState private var textFieldFocused

    var body: some View {
        CommunicationsView(textFieldFocused: _textFieldFocused)
            .frame(minWidth: GameWindowLayout.minimumChatWidth, minHeight: GameWindowLayout.minimumChatHeight,
                   maxHeight: .infinity, alignment: .top)
            .padding(6)
            .onAppear { DetachedPanels.shared.messages = true }
            .onDisappear { DetachedPanels.shared.messages = false }
    }
}

/*struct EverythingView_Previews: PreviewProvider {
    static var previews: some View {
        EverythingView()
    }
}*/
