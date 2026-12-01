//
//  ControlsView.swift
//  Parallax
//
//  Tutorial's first stop: the controls for whatever the player is holding,
//  then a button into the first tutorial mission. The keyboard list is read from the
//  keymap, so it always shows the keys that actually work.
//

import SwiftUI
import SinglePlayerAPI

enum ControlsPlatform: CaseIterable {
    case mac, iPad, tv

    static var current: ControlsPlatform {
        #if os(macOS)
        return .mac
        #elseif os(tvOS)
        return .tv
        #else
        return .iPad
        #endif
    }
}

enum ControllerLayout: Equatable {
    case standard  // macOS and iPad: one action per button
    case tv        // tvOS: LT adds a second action to most buttons
    case onScreen  // iPad without a controller: sticks and buttons on the glass (SSS-215)
}

enum ControlScheme: Equatable {
    case keyboardAndMouse
    case controller(ControllerLayout)

    var title: String {
        switch self {
        case .keyboardAndMouse: return "Keyboard and Mouse"
        case .controller(.onScreen): return "On-Screen Controls"
        case .controller: return "Game Controller"
        }
    }
}

struct ControlHint: Hashable {
    let input: String
    let action: String
}

enum ControlsGuide {

    /// On the Mac a connected controller isn't enough: one paired but left
    /// on the desk would hide the mouse from a mouse player. The controller
    /// names show only once the player uses it (SSS-259).
    static func scheme(platform: ControlsPlatform, controllerConnected: Bool,
                       lastInputWasController: Bool) -> ControlScheme {
        switch platform {
        case .tv:
            return .controller(.tv)
        case .mac:
            return controllerConnected && lastInputWasController ? .controller(.standard) : .keyboardAndMouse
        case .iPad:
            return controllerConnected ? .controller(.standard) : .controller(.onScreen)
        }
    }

    /// What a new player needs first.
    static func essentials(for scheme: ControlScheme, keymap: [Control: Command]) -> [ControlHint] {
        switch scheme {
        case .keyboardAndMouse:
            return keyboard([
                (.setCourse, "Set course toward the pointer"),
                (.speedFive, "Set speed"),
                (.fireTorpedo, "Fire a torpedo toward the pointer"),
                (.fireLaser, "Fire the laser toward the pointer"),
                (.toggleShields, "Shields up or down"),
                (.orbitOn, "Orbit a planet"),
                (.lockDestination, "Lock onto what is under the pointer"),
                (.quitGame, "Self destruct and leave"),
            ], keymap: keymap) + [
                ControlHint(input: "Escape", action: "Pause, or open the menu online"),
            ]
        case .controller(.onScreen):
            return hints([.steer, .slower, .faster, .aim, .torpedo, .phaser, .shields, .orbit, .lock],
                         scheme: scheme, keymap: keymap) + [
                ControlHint(input: "Pause, top left", action: "Pause, or open the menu online"),
                ControlHint(input: "Leave, top left", action: "Leave the game"),
            ]
        case .controller(.standard):
            return hints([.steer, .slower, .faster, .aim, .torpedo, .phaser, .shields, .orbit, .lock],
                         scheme: scheme, keymap: keymap) + [
                ControlHint(input: "Menu", action: "Pause, or open the menu online"),
            ]
        case .controller(.tv):
            return hints([.steer, .slower, .faster, .aim, .torpedo, .phaser, .shields, .orbit, .lock],
                         scheme: scheme, keymap: keymap) + [
                ControlHint(input: "Menu", action: "Pause a mission, or leave an online game"),
            ]
        }
    }

    /// What one control is called in a scheme, or nil if the scheme has no
    /// such control. The Controls screen and the tutorial prompts (SSS-195)
    /// both read this, so they can't disagree.
    static func hint(_ action: ControlAction, scheme: ControlScheme, keymap: [Control: Command]) -> ControlHint? {
        switch scheme {
        case .keyboardAndMouse:
            return keyboardHint(action, keymap: keymap)
        case .controller(.onScreen):
            switch action {
            case .steer: return ControlHint(input: "Left stick", action: "Steer")
            case .slower: return ControlHint(input: "Slower, above the left stick", action: "Slow down")
            case .faster: return ControlHint(input: "Faster, above the right stick", action: "Speed up")
            case .aim: return ControlHint(input: "Right stick", action: "Aim")
            case .torpedo: return ControlHint(input: "Torpedo button", action: "Fire a torpedo")
            case .phaser: return ControlHint(input: "Laser button", action: "Fire the laser")
            case .shields: return ControlHint(input: "Shield button", action: "Shields up or down")
            case .orbit: return ControlHint(input: "Orbit, at the bottom near a planet", action: "Orbit it")
            // A tap only steers; locking is in More, then a tap picks the target.
            case .lock: return ControlHint(input: "More, then Lock On, then tap it", action: "Lock on and fly to it")
            case .bomb: return ControlHint(input: "Bomb, at the bottom in orbit", action: "Bomb the planet")
            case .beamUp: return ControlHint(input: "Beam Up, at the bottom in orbit", action: "Beam armies up")
            case .beamDown: return ControlHint(input: "Beam Down, at the bottom in orbit", action: "Beam armies down")
            case .plasma: return ControlHint(input: "More, then Fire Plasma, then tap", action: "Fire plasma")
            case .tractor: return ControlHint(input: "More, then Tractor Beam, then tap it", action: "Tractor a ship")
            case .beamsOff: return ControlHint(input: "More, then Beams Off", action: "Tractor and pressor off")
            }
        case .controller(let layout):
            switch action {
            case .steer: return ControlHint(input: layout == .tv ? "Left stick" : "Left stick or D-pad", action: "Steer")
            case .slower: return ControlHint(input: "Left shoulder", action: "Slower")
            case .faster: return ControlHint(input: "Right shoulder", action: "Faster")
            case .aim: return ControlHint(input: "Right stick", action: "Aim")
            case .torpedo: return ControlHint(input: "A", action: "Fire a torpedo")
            case .phaser: return ControlHint(input: "B", action: "Fire the laser")
            case .shields: return ControlHint(input: "X", action: "Shields up or down")
            case .orbit: return ControlHint(input: "Hold LT, press Y", action: "Orbit a planet")
            // The Right Trigger ring, the same on every controller (SSS-21):
            // the aim as it opens picks the target.
            case .lock:
                return ControlHint(input: ring(.lockStarbasePlanet), action: "Lock onto the planet you aim at, or the one ahead")
            case .tractor:
                return ControlHint(input: ring(.tractorOn), action: "Tractor the ship you aim at, or the nearest enemy")
            case .beamsOff:
                return ControlHint(input: ring(.tractorPressorOff), action: "Tractor and pressor off")
            case .plasma:
                return ControlHint(input: "Tap RT", action: "Fire plasma")
            case .bomb: return ControlHint(input: "Hold LT, D-pad left", action: "Bomb a planet")
            case .beamUp: return ControlHint(input: "Hold LT, D-pad up", action: "Beam armies up")
            case .beamDown: return ControlHint(input: "Hold LT, D-pad down", action: "Beam armies down")
            }
        }
    }

    static func hints(_ actions: [ControlAction], scheme: ControlScheme, keymap: [Control: Command]) -> [ControlHint] {
        actions.compactMap { hint($0, scheme: scheme, keymap: keymap) }
    }

    private static func keyboardHint(_ action: ControlAction, keymap: [Control: Command]) -> ControlHint? {
        let entry: (Command, String)
        switch action {
        case .steer: entry = (.setCourse, "Steer toward the pointer")
        case .faster:
            guard let speeds = speedKeys(keymap) else { return nil }
            return ControlHint(input: speeds, action: "Set speed")
        case .slower: entry = (.speedDecrease, "Slower")
        case .aim: return ControlHint(input: "The pointer", action: "Aim")
        case .torpedo: entry = (.fireTorpedo, "Fire a torpedo toward the pointer")
        case .phaser: entry = (.fireLaser, "Fire the laser toward the pointer")
        case .shields: entry = (.toggleShields, "Shields up or down")
        case .lock: entry = (.lockDestination, "Lock onto what is under the pointer")
        // The Mac's keys only switch these on, as COW's do (SSS-342).
        case .orbit: entry = (.orbitOn, "Orbit a planet")
        case .bomb: entry = (.bombOn, "Bomb a planet")
        case .beamUp: entry = (.beamUp, "Beam armies up")
        case .beamDown: entry = (.beamDown, "Beam armies down")
        case .plasma: entry = (.firePlasma, "Fire plasma toward the pointer")
        case .tractor: entry = (.tractorOn, "Tractor the ship under the pointer")
        case .beamsOff: entry = (.tractorPressorOff, "Tractor and pressor off")
        }
        return keyboard([entry], keymap: keymap).first
    }

    /// What each keyboard command is called, on the Controls screen and in
    /// Help > Keyboard Controls (SSS-312), so the two never disagree.
    static let keyboardNames: [Command: String] = [
        .setCourse: "Steer toward the pointer",
        .fireTorpedo: "Fire a torpedo toward the pointer",
        .fireLaser: "Fire the laser toward the pointer",
        .toggleShields: "Shields up or down",
        .lockDestination: "Lock onto what is under the pointer",
        .orbitOn: "Orbit a planet",
        .orbit: "Orbit on or off",
        .quitGame: "Self destruct and leave",
        .selfDestruct: "Self destruct, then leave once the ship is gone",
        .message: "Write a message",
        .speedDecrease: "Slower",
        .speedIncrease: "Faster",
        .cloak: "Cloak",
        .repairOn: "Repair",
        .repair: "Repair on or off",
        .firePlasma: "Fire plasma",
        .detEnemy: "Detonate enemy torpedoes",
        .detOwn: "Detonate your own torpedoes",
        .beamUp: "Beam armies up",
        .beamDown: "Beam armies down",
        .bombOn: "Bomb a planet",
        .bomb: "Bomb on or off",
        .tractorBeam: "Tractor beam",
        .pressorBeam: "Pressor beam",
        .tractorOrBeamsOff: "Tractor the ship under the pointer, or turn beams off",
        .pressorOrBeamsOff: "Pressor the ship under the pointer, or turn beams off",
        .tractorPressorOff: "Beams off",
        .dockingPermission: "Allow docking",
        .information: "Information on what is under the pointer",
        .practiceRobot: "Send in a practice robot",
        .refit: "Change ship (orbit your home planet)",
    ]

    /// Everything else, for later.
    static func more(for scheme: ControlScheme, keymap: [Control: Command]) -> [ControlHint] {
        switch scheme {
        case .keyboardAndMouse:
            let order: [Command] = [
                .speedDecrease, .speedIncrease, .cloak, .repairOn, .firePlasma, .detEnemy, .detOwn, .beamUp,
                .beamDown, .bombOn, .tractorOrBeamsOff, .pressorOrBeamsOff, .tractorPressorOff, .dockingPermission,
                .information, .practiceRobot, .message, .selfDestruct,
            ]
            return keyboard(order.map { ($0, keyboardNames[$0] ?? $0.rawValue) }, keymap: keymap)
        case .controller(.onScreen):
            return [
                ControlHint(input: "Cloak button", action: "Cloak"),
                ControlHint(input: "Beam Up, Beam Down, Bomb", action: "Appear at the bottom while in orbit"),
                ControlHint(input: "More, top left", action: "Repair, tractor, pressor, detonate, plasma and more"),
                ControlHint(input: "Tap the map", action: "Steer toward the tap"),
                ControlHint(input: "Pinch", action: "Zoom the map"),
                ControlHint(input: "A game controller", action: "Works too; the on-screen controls hide"),
            ]
        case .controller(let layout):
            // The LT chords and the RT ring are the same on every controller
            // (SSS-21); only LT on its own differs.
            let loneLT = layout == .tv ? [] : [ControlHint(input: "LT, tap and release", action: "Detonate enemy torpedoes")]
            return [ControlHint(input: "Y", action: "Cloak")] + loneLT + [
                ControlHint(input: "Tap RT", action: "Fire plasma"),
                ControlHint(input: "Hold LT, press A", action: "Fire plasma"),
                ControlHint(input: "Hold LT, press B", action: "Detonate enemy torpedoes"),
                ControlHint(input: "Hold LT, press X", action: "Repair"),
                ControlHint(input: "Hold LT, a shoulder", action: "Stop, or full speed"),
                ControlHint(input: "Hold LT, D-pad up or down", action: "Beam armies up or down"),
                ControlHint(input: "Hold LT, D-pad left", action: "Bomb a planet"),
                ControlHint(input: "Hold LT, D-pad right", action: "Detonate your own torpedoes"),
                ControlHint(input: ring(.tractorOn), action: "Tractor the ship you aim at, or the nearest enemy"),
                ControlHint(input: ring(.pressorOn), action: "Pressor: push that ship away"),
                ControlHint(input: ring(.tractorPressorOff), action: "Tractor and pressor off"),
                ControlHint(input: "Hold RT, a diagonal", action: "Docking, practice robot, refit (change ship at your home planet), coup"),
                ControlHint(input: "Hold RT, let go in the middle", action: "Close the ring, doing nothing"),
            ]
        }
    }

    /// "Hold RT, right stick up": where a command sits in the RT ring.
    static func ring(_ command: RadialMenuCommand) -> String {
        "Hold RT, right stick \(command.directionName)"
    }

    // MARK: - Keyboard names

    private static func keyboard(_ entries: [(Command, String)], keymap: [Control: Command]) -> [ControlHint] {
        entries.compactMap { command, action in
            let input = command == .speedFive ? speedKeys(keymap) : inputs(for: command, keymap: keymap)
            guard let input else { return nil }
            return ControlHint(input: input, action: action)
        }
    }

    /// "0 to 9" when the number keys still set speeds 0 to 9.
    private static func speedKeys(_ keymap: [Control: Command]) -> String? {
        digitsSetSpeeds(keymap) ? "0 to 9" : inputs(for: .speedFive, keymap: keymap)
    }

    /// True while the number keys still set speeds 0 to 9.
    static func digitsSetSpeeds(_ keymap: [Control: Command]) -> Bool {
        let digits: [(Control, Command)] = [
            (.zeroKey, .speedZero), (.oneKey, .speedOne), (.twoKey, .speedTwo), (.threeKey, .speedThree),
            (.fourKey, .speedFour), (.fiveKey, .speedFive), (.sixKey, .speedSix), (.sevenKey, .speedSeven),
            (.eightKey, .speedEight), (.nineKey, .speedNine),
        ]
        return digits.allSatisfy { keymap[$0.0] == $0.1 }
    }

    /// The mouse button first, then keys in alphabetical order, as a list:
    /// "k", "Right-click or k", "Left-click, a or t".
    static func inputs(for command: Command, keymap: [Control: Command]) -> String? {
        let controls = keymap.filter { $0.value == command }.map(\.key)
        guard !controls.isEmpty else { return nil }
        let mice = controls.compactMap(mouseName).sorted()
        let keys = controls.compactMap(keyName).sorted { $0.lowercased() == $1.lowercased() ? $0 > $1 : $0.lowercased() < $1.lowercased() }
        let names = mice + keys
        guard names.count > 2 else { return names.joined(separator: " or ") }
        return names.dropLast().joined(separator: ", ") + " or " + names.last!
    }

    private static func mouseName(_ control: Control) -> String? {
        switch control {
        case .leftMouse: return "Left-click"
        case .rightMouse: return "Right-click"
        case .otherMouse: return "Middle-click"
        case .optionLeftMouse: return "Option-click"
        default: return nil
        }
    }

    private static func keyName(_ control: Control) -> String? {
        guard control.rawValue.hasSuffix(" key") else { return nil }
        let key = String(control.rawValue.dropLast(4))
        if key == "spacebar" { return "Space" }
        if key.count == 1, let first = key.first, first.isUppercase {
            return "Shift-\(key)"
        }
        return key
    }
}

// MARK: - Screen

struct ControlsView: View {
    @EnvironmentObject var gameStateManager: GameStateManager
    @EnvironmentObject var catalog: MissionCatalog
    @Environment(\.keymapController) var keymapController
    @Environment(\.horizontalSizeClass) var hSizeClass

    @ObservedObject private var controllers = GameControllerManager.shared

    private var scheme: ControlScheme {
        ControlsGuide.scheme(platform: .current, controllerConnected: controllers.isPhysicalControllerConnected,
                             lastInputWasController: controllers.lastInputWasController)
    }

    private var keymap: [Control: Command] {
        keymapController?.keymap ?? [:]
    }

    var body: some View {
        VStack(spacing: 16) {
            header

            #if os(tvOS)
            ControllerNeededNote()
            #endif

            Text(ControlsCopy.intro(schemeTitle: scheme.title, tutorialTitle: catalog.tutorialMissions.first?.title))
                .font(.headline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            ScrollView {
                if hSizeClass == .compact {
                    VStack(alignment: .leading, spacing: 24) {
                        section("Start here", ControlsGuide.essentials(for: scheme, keymap: keymap))
                        section("More controls", ControlsGuide.more(for: scheme, keymap: keymap))
                    }
                } else {
                    HStack(alignment: .top, spacing: 48) {
                        section("Start here", ControlsGuide.essentials(for: scheme, keymap: keymap))
                        section("More controls", ControlsGuide.more(for: scheme, keymap: keymap))
                    }
                }
            }
            #if os(tvOS)
            .frame(maxWidth: 1700)   // Apple TV text is large; give the grid the room (SSS-243)
            #else
            .frame(maxWidth: 1100)
            #endif

            // The open build has no tutorial to fly (SSS-334).
            if catalog.availability.showsTutorial {
                Button(ControlsCopy.flyButton(tutorialTitle: catalog.tutorialMissions.first?.title)) {
                    PlayMenuItem.startFirstTutorialMission(gameStateManager: gameStateManager, catalog: catalog)
                }
                #if !os(tvOS)
                .buttonStyle(.borderedProminent)
                #endif
                .font(.headline)
                .disabled(hSizeClass == .compact)   // no room to play (SSS-219)
                #if os(tvOS)
                .needsGameController()   // the Siri Remote can't fly (SSS-239)
                #endif
            }
            if hSizeClass == .compact, catalog.availability.showsTutorial {
                Text(RoomToPlay.needMoreRoom)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
        }
        .padding()
        #if os(tvOS)
        .onExitCommand(perform: back)
        #endif
    }

    /// The Play menu, or How To Play when that opened this screen.
    private var header: some View {
        GuideHeader(title: "Controls", back: back)
    }

    private func back() {
        gameStateManager.gameScreen = gameStateManager.guideReturnScreen
    }

    private func section(_ title: String, _ hints: [ControlHint]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.title3)
                .fontWeight(.semibold)
            // The input column sizes to its widest entry; the action takes the rest.
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 8) {
                ForEach(hints, id: \.self) { hint in
                    GridRow {
                        Text(hint.input)
                            .fontWeight(.semibold)
                            .fixedSize()
                        Text(hint.action)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)   // wrap, never truncate
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Keyboard Controls list (SSS-312)

struct KeyboardControlsRow: Hashable {
    let input: String
    let action: String
}

struct KeyboardControlsGroup: Hashable {
    enum Kind: CaseIterable {
        case flying, weapons, shieldsAndRepair, lockingAndTractors, planetsAndArmies, other
        /// RCD calls to your team (SSS-348).
        case distressCalls
        /// Shortcuts outside the keymap (menus and Escape); fixed.
        case game

        var title: String {
            switch self {
            case .flying: return "Flying"
            case .weapons: return "Weapons"
            case .shieldsAndRepair: return "Shields and repair"
            case .lockingAndTractors: return "Locking and tractors"
            case .planetsAndArmies: return "Planets and armies"
            case .other: return "Other"
            case .distressCalls: return "Distress calls"
            case .game: return "Game"
            }
        }

        /// The keymap commands in the group, in the order they are listed.
        /// Other takes every command no other group names, so a new command
        /// is never missing from the list.
        var commands: [Command] {
            switch self {
            case .flying:
                return [.setCourse, .speedZero, .speedOne, .speedTwo, .speedThree, .speedFour, .speedFive,
                        .speedSix, .speedSeven, .speedEight, .speedNine, .speedTen, .speedEleven, .speedTwelve,
                        .speedMax, .speedHalf, .speedDecrease, .speedIncrease]
            case .weapons:
                return [.fireTorpedo, .fireLaser, .firePlasma, .detEnemy, .detOwn]
            case .shieldsAndRepair:
                return [.toggleShields, .raiseShields, .lowerShields, .repairOn, .repair, .cloak, .cloakUp, .cloakDown]
            case .lockingAndTractors:
                return [.lockDestination, .lockStarbasePlanet, .tractorOrBeamsOff, .pressorOrBeamsOff, .tractorBeam,
                        .tractorOn, .pressorBeam, .pressorOn, .tractorPressorOff]
            case .planetsAndArmies:
                return [.orbitOn, .orbit, .bombOn, .bomb, .beamUp, .beamDown, .dockingPermission, .coup, .refit]
            case .other:
                let placed = Set(Kind.allCases.filter { $0 != .other }.flatMap(\.commands))
                return Command.allCases.filter { !placed.contains($0) && !KeyboardControlsList.doNothing.contains($0) }
            case .distressCalls:
                return Command.allCases.filter { $0.distressType != nil }
            case .game:
                return []
            }
        }
    }

    let kind: Kind
    let rows: [KeyboardControlsRow]
}

enum KeyboardControlsList {
    /// Commands that do nothing today, so they are left out. Take a command
    /// off this list when it starts to work (Refit did, SSS-288).
    static let doNothing: Set<Command> = [.nothing]

    /// The shortcuts in ParallaxCommands that matter in a game, plus Escape
    /// (PointingView). Keep in step with that menu.
    static let gameShortcuts: [KeyboardControlsRow] = [
        KeyboardControlsRow(input: "Escape or Command-P", action: "Pause, or resume"),
        KeyboardControlsRow(input: "Command-?", action: "How To Play (before a game starts)"),
        KeyboardControlsRow(input: "Command-,", action: "Preferences"),
        KeyboardControlsRow(input: "Escape", action: "In the message field: stop writing and fly again"),
        KeyboardControlsRow(input: "s, d, c, b, a or o",
                            action: "In the ship picker: change to scout, destroyer, cruiser, battleship, assault ship or starbase"),
    ]

    /// Names for commands the Controls screen does not describe.
    private static let extraNames: [Command: String] = [
        .speedZero: "Speed 0", .speedOne: "Speed 1", .speedTwo: "Speed 2", .speedThree: "Speed 3",
        .speedFour: "Speed 4", .speedFive: "Speed 5", .speedSix: "Speed 6", .speedSeven: "Speed 7",
        .speedEight: "Speed 8", .speedNine: "Speed 9",
        .speedTen: "Speed 10", .speedEleven: "Speed 11", .speedTwelve: "Speed 12",
        .speedMax: "Maximum speed", .speedHalf: "Half speed",
        .raiseShields: "Shields up", .lowerShields: "Shields down",
        .cloakUp: "Cloak on", .cloakDown: "Cloak off",
        .lockStarbasePlanet: "Lock onto a planet or starbase near the pointer",
        .tractorOn: "Tractor beam on", .pressorOn: "Pressor beam on",
        .coup: "Take over your home planet",
        .extendedInformation: "Full information on the ship under the pointer",
        .keyboardControls: "Show this list of keys",
    ].merging(distressNames) { name, _ in name }

    /// The distress calls (SSS-348): what each tells your team. "Pointer"
    /// is what is under the mouse pointer.
    private static let distressNames: [Command: String] = [
        .distressHelp: "Call for help, with your ship's state",
        .distressCarrying: "Tell your team how many armies you carry",
        .distressTaking: "Taking the planet at the pointer with armies",
        .distressOgg: "Ask for help attacking the ship at the pointer",
        .distressBomb: "Ask for help bombing the planet at the pointer",
        .distressSpaceControl: "Ask for help holding space at the planet at the pointer",
        .distressSavePlanet: "Emergency at the planet at the pointer",
        .distressBaseOgg: "Attack the starbase together with the friend at the pointer",
        .distressHelp1: "Ask for help, with your ship's state",
        .distressHelp2: "Ask for help, with your ship's state",
        .distressEscorting: "Escorting the friend at the pointer",
        .distressOgging: "Attacking the enemy at the pointer",
        .distressBombing: "Bombing the planet at the pointer",
        .distressControlling: "Holding space at the planet at the pointer",
        .distressAntiBombing: "Stopping the bomber at the pointer",
        .distressDontBomb: "Leave the planet at the pointer for you to bomb",
        .distressDoing1: "Where you are and the armies you carry",
        .distressDoing2: "Where you are and the armies you carry",
        .distressFreeBeer: "The ship at the pointer is an easy kill",
        .distressNoGas: "The ship at the pointer is out of fuel",
        .distressCrippled: "The ship at the pointer is badly damaged",
        .distressPickup: "The ship at the pointer picked up armies",
        .distressPop: "Armies on the planet at the pointer",
        .distressOther1: "Your ship's state and where you are",
        .distressOther2: "Your ship's state and where you are",
    ]

    private static let digitSpeeds: Set<Command> = [
        .speedZero, .speedOne, .speedTwo, .speedThree, .speedFour,
        .speedFive, .speedSix, .speedSeven, .speedEight, .speedNine,
    ]

    static func name(for command: Command) -> String {
        if let name = ControlsGuide.keyboardNames[command] ?? extraNames[command] {
            return name
        }
        // No curated name: drop any "(note)" from the internal one.
        return command.rawValue.components(separatedBy: " (").first ?? command.rawValue
    }

    /// Every key and mouse button that has a command, grouped for scanning.
    /// Reads the keymap it is given, so changes made in Preferences show.
    /// Keys set to a command that does nothing are left out, and so are
    /// groups left empty. The Game group comes last.
    static func groups(keymap: [Control: Command]) -> [KeyboardControlsGroup] {
        let collapse = ControlsGuide.digitsSetSpeeds(keymap)
        return KeyboardControlsGroup.Kind.allCases.compactMap { kind in
            if kind == .game { return KeyboardControlsGroup(kind: .game, rows: gameShortcuts) }
            var rows: [KeyboardControlsRow] = []
            for command in kind.commands {
                if collapse && digitSpeeds.contains(command) {
                    if command == .speedZero {
                        rows.append(KeyboardControlsRow(input: "0 to 9", action: "Speed 0 to 9"))
                    }
                    continue
                }
                guard let input = ControlsGuide.inputs(for: command, keymap: keymap) else { continue }
                rows.append(KeyboardControlsRow(input: input, action: name(for: command)))
            }
            return rows.isEmpty ? nil : KeyboardControlsGroup(kind: kind, rows: rows)
        }
    }
}

/// The Controls screen's words that name the first tutorial mission, whose title comes from the content (SSS-401).
enum ControlsCopy {
    static func intro(schemeTitle: String, tutorialTitle: String?) -> String {
        let lead = "Here are the controls for your \(schemeTitle.lowercased())."
        return tutorialTitle.map { lead + " \($0) lets you try them." } ?? lead
    }

    static func flyButton(tutorialTitle: String?) -> String {
        tutorialTitle.map { "Fly \($0)" } ?? "Fly the First Mission"
    }
}
