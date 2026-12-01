//
//  GameControllerManager.swift
//  Netrek
//
//  Copyright (c) 2026 Silent Spice LLC
//

import Foundation
import NetrekProtocol
import GameController
import CoreGraphics
import CoreHaptics

#if os(macOS)
import Cocoa
#elseif os(iOS) || os(tvOS)
import UIKit
#endif


/// Buttons that can be chorded with the left trigger on macOS and iPadOS
enum ChordButton: CaseIterable {
    case a, b, x, y, leftShoulder, rightShoulder
    case dpadUp, dpadDown, dpadLeft, dpadRight
}

/// Left trigger as a chord modifier (macOS and iPadOS), matching the tvOS chords:
/// LT+A = Plasma, LT+B = Det Enemy, LT+X = Repair (SSS-21),
/// LT+Y = Orbit, LT+Left Shoulder = Speed 0, LT+Right Shoulder = Max speed,
/// LT+D-pad = Beam Up (up), Beam Down (down), Bomb (left), Det Own (right).
/// LT on its own still detonates enemy torps, on release, and only when no
/// chord button was pressed while it was held.
struct LeftTriggerChord {
    private(set) var isHeld = false
    private var usedAsChord = false

    /// The command a chorded button maps to
    static func command(for button: ChordButton) -> Command {
        switch button {
        case .a: return .firePlasma
        case .b: return .detEnemy
        case .x: return .repair
        case .y: return .orbit
        case .leftShoulder: return .speedZero
        case .rightShoulder: return .speedMax
        case .dpadUp: return .beamUp
        case .dpadDown: return .beamDown
        case .dpadLeft: return .bomb
        case .dpadRight: return .detOwn
        }
    }

    /// Whether the chord's command is aimed (plasma, along the right stick).
    static func needsAim(_ button: ChordButton) -> Bool {
        command(for: button) == .firePlasma
    }

    /// Left trigger pressed or released. Returns the command to run, if any.
    mutating func triggerChanged(pressed: Bool) -> Command? {
        if pressed {
            isHeld = true
            usedAsChord = false
            return nil
        }
        let wasLoneTap = isHeld && !usedAsChord
        isHeld = false
        usedAsChord = false
        return wasLoneTap ? .detEnemy : nil
    }

    /// A chord-capable button was pressed. Returns the chord command if the
    /// trigger is held, or nil if the button should act normally.
    mutating func buttonPressed(_ button: ChordButton) -> Command? {
        guard isHeld else { return nil }
        usedAsChord = true
        return Self.command(for: button)
    }

    /// Controller went away mid-hold
    mutating func reset() {
        isHeld = false
        usedAsChord = false
    }
}

/// What flies the ship on this platform (SSS-239). On Apple TV only a game
/// controller can; the Siri Remote works the menus. The Mac has a keyboard
/// and the iPad has touch, so they never wait for a controller.
enum FlightControls: Equatable {
    case gameControllerOnly
    case builtIn

    static var current: FlightControls {
        #if os(tvOS)
        return .gameControllerOnly
        #else
        return .builtIn
        #endif
    }

    /// Shown beside a start button held back for want of a controller.
    static let connectToFly = "Connect a game controller to fly."

    /// Whether a mission or skirmish can start.
    func canFly(controllerConnected: Bool) -> Bool {
        self == .builtIn || controllerConnected
    }

    /// Whether controller presses go straight to the game rather than to
    /// the screen (tvOS focus engine). Without a controller to fly, the
    /// screen keeps the Siri Remote so its Menu press can pause. The refit
    /// picker takes the controller for the focus engine too (SSS-288).
    static func gameTakesControllerInput(gameOnScreen: Bool, isPaused: Bool, controllerConnected: Bool,
                                         refitPickerOpen: Bool = false) -> Bool {
        gameOnScreen && !isPaused && controllerConnected && !refitPickerOpen
    }
}

/// What a Menu press on a controller or the Siri Remote does (tvOS).
enum MenuPress: Equatable {
    /// Open the pause menu: over a mission or skirmish it pauses the game;
    /// online it only offers Resume or Leave Game, since a public server
    /// can't pause. Menu used to leave an online game at once.
    case pause
    /// The screen has the input and handles Menu itself.
    case leaveToScreen

    static func action(gameTakesInput: Bool) -> MenuPress {
        gameTakesInput ? .pause : .leaveToScreen
    }
}

/// Manages MFI game controller connections and input handling for Netrek
class GameControllerManager: ObservableObject {

    /// Singleton instance
    static let shared = GameControllerManager()

    /// Whether a game controller is currently connected
    @Published var isControllerConnected: Bool = false

    /// A controller the player is holding is connected, not counting the
    /// iPad's on-screen controller (SSS-215). Decides whether the on-screen
    /// one shows, and which control names the tutorial uses.
    @Published private(set) var isPhysicalControllerConnected: Bool = false

    /// Whether the player last used a game controller (true) or the mouse
    /// and keyboard (false). On the Mac a controller that is paired but left
    /// on the desk still counts as connected, so the hints follow what the
    /// player actually uses (SSS-259).
    @Published private(set) var lastInputWasController: Bool = false

    /// The on-screen controller (GCVirtualController) while it shows, as
    /// its host confirms once connected.
    private(set) weak var onScreenController: GCController?

    /// What GameController calls its on-screen controller: "Apple Touch
    /// Controller" when it draws the controls, "Touch Controller" when the
    /// app draws them (iPadOS 26). The connect notification can arrive
    /// before the host's confirmation, or after the host has hidden it
    /// again, so the name is what recognises it.
    nonisolated static func isOnScreenVendorName(_ name: String?) -> Bool {
        name?.hasSuffix("Touch Controller") == true
    }

    private func isOnScreen(_ controller: GCController?) -> Bool {
        guard let controller else { return false }
        return controller === onScreenController || Self.isOnScreenVendorName(controller.vendorName)
    }

    /// Play-testing the on-screen controller where a real one is always
    /// connected (the simulator passes the Mac's through): launch with
    /// -ignoreRealControllers.
    private static let ignoringRealControllers: Bool = {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-ignoreRealControllers")
        #else
        return false
        #endif
    }()

    /// The right stick's last push and when, so a Lock, tractor or
    /// pressor still follows the aim after the thumb lets go to pick in the
    /// quick menu.
    private var lastRightStickAim: (aim: CGVector, at: Date)?

    /// How long a let-go right stick still counts as aiming.
    static let aimHoldsFor: TimeInterval = 2

    /// The Right Trigger: tap for plasma, hold for the quick menu (SSS-21).
    private var rightTrigger = RightTriggerMenu()

    /// The aim caught as the quick menu opened: the target for tractor,
    /// pressor and lock, and for anything fired while it is open, since the
    /// right stick is busy picking.
    private var menuAim: CGVector?

    /// A short rumble each time a new wedge lights, where the controller can.
    private let rumble = ControllerRumble()

    /// Whether the radial quick menu is currently displayed
    @Published private(set) var radialMenuActive: Bool = false

    /// Currently highlighted wedge in the radial menu
    @Published private(set) var radialMenuSelection: RadialMenuCommand? = nil

    /// Why Refit can't change ship here, found as its wedge lit (SSS-288).
    private var refitBlockedWhenLit: String?

    /// The line under the menu: what letting go will do, naming the target.
    @Published private(set) var radialMenuReadout: String = RadialMenuReadout.text(selection: nil, target: nil)

    #if os(tvOS)
    /// Whether controller presses go straight to the game, as the app's
    /// GCEventViewController is set (SSS-239). When false the screen has
    /// the input and handles Menu itself, so the handlers here stay out.
    var gameTakesInput = false
    #endif

    /// Dependencies for command execution and game state
    weak var keymapController: KeymapController?
    weak var gameStateProvider: (any GameStateProviding)?

    /// Left trigger chord state for the macOS/iPadOS mapping
    private var leftTriggerChord = LeftTriggerChord()

    /// Current input state from analog sticks
    let inputState = GameControllerInputState()

    /// Currently connected controller
    private(set) var connectedController: GCController?

    /// Timer for processing continuous analog input at 20Hz
    private var inputTimer: Timer?

    /// Timer interval matching game update rate
    private let timerInterval = 1.0 / Double(UPDATE_RATE)

    private init() {
        setupNotifications()
        #if DEBUG
        showMenuForScreenshots()
        RefitController.shared.showForScreenshots()
        RefitController.shared.runRefitTest()
        #endif
    }

    deinit {
        stopInputTimer()
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Setup

    /// Subscribe to controller connect/disconnect notifications
    private func setupNotifications() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(controllerDidConnect),
            name: .GCControllerDidConnect,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(controllerDidDisconnect),
            name: .GCControllerDidDisconnect,
            object: nil
        )

        #if os(tvOS)
        GCController.controllers().forEach(setupRemoteMenu)
        #endif

        // Check for already connected controllers
        if !Self.ignoringRealControllers, let controller = Self.firstFlyingController(in: GCController.controllers()) {
            connectController(controller)
        }
        updatePhysicalControllerConnected()
    }

    /// Only a controller with sticks and triggers can fly the ship. On Apple TV
    /// the Siri Remote is also a GCController (a micro gamepad); counting it
    /// hid the "connect a game controller" overlay from Siri Remote players.
    nonisolated static func canFly(_ controller: GCController) -> Bool {
        controller.extendedGamepad != nil
    }

    nonisolated static func firstFlyingController(in controllers: [GCController]) -> GCController? {
        controllers.first(where: canFly)
    }

    /// A stick pushed this far is the player using the controller, not a
    /// worn stick drifting near the centre.
    nonisolated static let deliberateStickTravel: Float = 0.5

    nonisolated static func isDeliberate(stickX x: Float, y: Float) -> Bool {
        abs(x) >= deliberateStickTravel || abs(y) >= deliberateStickTravel
    }

    /// Records which kind of input the player just used (SSS-259).
    func noteInput(fromController: Bool) {
        DispatchQueue.main.async {
            if self.lastInputWasController != fromController {
                self.lastInputWasController = fromController
            }
        }
    }

    // MARK: - Controller Connection

    @objc private func controllerDidConnect(_ notification: Notification) {
        guard let controller = notification.object as? GCController else { return }
        debugPrint("GameControllerManager: Controller connected - \(controller.vendorName ?? "Unknown")")
        #if os(tvOS)
        setupRemoteMenu(controller)
        #endif
        guard Self.canFly(controller) else { return }
        guard !Self.ignoringRealControllers || isOnScreen(controller) else { return }
        updatePhysicalControllerConnected()
        if connectedController == nil {
            connectController(controller)
        } else if let current = connectedController, isOnScreen(current), !isOnScreen(controller) {
            // A real controller takes over from the on-screen one, whose
            // host then hides it.
            disconnectController()
            connectController(controller)
        }
    }

    /// The on-screen controller's host confirms which GCController it is,
    /// once connected; nil when it is taken away.
    func setOnScreenController(_ controller: GCController?) {
        onScreenController = controller
        updatePhysicalControllerConnected()
    }

    private func updatePhysicalControllerConnected(excluding gone: GCController? = nil) {
        let physical = !Self.ignoringRealControllers && GCController.controllers().contains {
            $0 !== gone && !isOnScreen($0) && Self.canFly($0)
        }
        DispatchQueue.main.async {
            if self.isPhysicalControllerConnected != physical {
                self.isPhysicalControllerConnected = physical
            }
        }
    }

    @objc private func controllerDidDisconnect(_ notification: Notification) {
        guard let controller = notification.object as? GCController else { return }
        debugPrint("GameControllerManager: Controller disconnected - \(controller.vendorName ?? "Unknown")")

        updatePhysicalControllerConnected(excluding: controller)
        if connectedController === controller {
            disconnectController()
            // Another game controller may still be connected; prefer one
            // the player is holding over the on-screen one.
            let others = GCController.controllers().filter { $0 !== controller }
            let next = Self.firstFlyingController(in: others.filter { !isOnScreen($0) })
                ?? Self.firstFlyingController(in: others.filter { isOnScreen($0) })
            if let next {
                connectController(next)
            }
        }
        if controller === onScreenController {
            onScreenController = nil
        }
    }

    private func connectController(_ controller: GCController) {
        connectedController = controller
        rumble.attach(controller)
        setupControllerHandlers(controller)
        startInputTimer()
        DispatchQueue.main.async {
            self.isControllerConnected = true
        }
        if !isOnScreen(controller) {
            ControllerNotice.shared.post(.connected)   // a toast, not a game message (SSS-366)
        }
    }

    private func disconnectController() {
        let wasOnScreen = isOnScreen(connectedController)
        stopInputTimer()
        inputState.reset()
        leftTriggerChord.reset()
        closeMenu()
        rumble.attach(nil)
        connectedController = nil
        DispatchQueue.main.async {
            self.isControllerConnected = false
        }
        if !wasOnScreen {
            ControllerNotice.shared.post(.disconnected)
        }
    }

    // MARK: - Controller Handlers

    private func setupControllerHandlers(_ controller: GCController) {
        guard let gamepad = controller.extendedGamepad else {
            debugPrint("GameControllerManager: Controller does not have extended gamepad profile")
            return
        }

        // Any pressed button or pushed stick means the player is using the
        // controller, so the hints switch to controller names (SSS-259).
        gamepad.valueChangedHandler = { [weak self] _, element in
            if let button = element as? GCControllerButtonInput {
                guard button.isPressed else { return }
            } else if let stick = element as? GCControllerDirectionPad {
                guard Self.isDeliberate(stickX: stick.xAxis.value, y: stick.yAxis.value) else { return }
            }
            self?.noteInput(fromController: true)
        }

        // Left Stick - continuous course input (handled in timer)
        gamepad.leftThumbstick.valueChangedHandler = { [weak self] _, xValue, yValue in
            self?.inputState.leftStickX = xValue
            self?.inputState.leftStickY = yValue
        }

        // Right Stick - continuous aim input (handled in timer)
        gamepad.rightThumbstick.valueChangedHandler = { [weak self] _, xValue, yValue in
            self?.inputState.rightStickX = xValue
            self?.inputState.rightStickY = yValue
            if self?.inputState.rightStickActive == true {
                self?.lastRightStickAim = (CGVector(dx: CGFloat(xValue), dy: CGFloat(yValue)), Date())
            }
        }

        // Right Trigger - a tap fires plasma, a hold opens the quick menu,
        // on every platform (SSS-21)
        gamepad.rightTrigger.valueChangedHandler = { [weak self] _, value, _ in
            self?.rightTriggerChanged(value)
        }

        #if os(tvOS)
        setupTvOSHandlers(gamepad)
        #else
        setupDefaultHandlers(gamepad)
        #endif
    }

    // MARK: - Platform-Specific Handlers

    #if os(tvOS)
    /// tvOS three-tier input: direct, LT chord, RT radial menu
    private func setupTvOSHandlers(_ gamepad: GCExtendedGamepad) {
        // Helper to check if left trigger is held as a modifier
        let isShifted = { gamepad.leftTrigger.value > 0.5 }

        // A Button: Fire Torpedo / LT+A: Fire Plasma
        gamepad.buttonA.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            if isShifted() {
                self?.executeCommand(.firePlasma, withAim: true)
            } else {
                self?.executeCommand(.fireTorpedo, withAim: true)
            }
        }

        // B Button: Fire Laser / LT+B: Det Enemy Torps
        gamepad.buttonB.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            if isShifted() {
                self?.executeCommand(.detEnemy, withAim: false)
            } else {
                self?.executeCommand(.fireLaser, withAim: true)
            }
        }

        // X Button: Toggle Shields / LT+X: Repair
        gamepad.buttonX.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            if isShifted() {
                self?.executeCommand(.repair, withAim: false)
            } else {
                self?.executeCommand(.toggleShields, withAim: false)
            }
        }

        // Y Button: Toggle Cloak / LT+Y: Orbit
        gamepad.buttonY.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            if isShifted() {
                self?.executeCommand(.orbit, withAim: false)
            } else {
                self?.executeCommand(.cloak, withAim: false)
            }
        }

        // L Shoulder: Speed Decrease / LT+L Shoulder: Speed Zero
        gamepad.leftShoulder.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            if isShifted() {
                self?.executeCommand(.speedZero, withAim: false)
            } else {
                self?.executeCommand(.speedDecrease, withAim: false)
            }
        }

        // R Shoulder: Speed Increase / LT+R Shoulder: Speed Max
        gamepad.rightShoulder.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            if isShifted() {
                self?.executeCommand(.speedMax, withAim: false)
            } else {
                self?.executeCommand(.speedIncrease, withAim: false)
            }
        }

        // Left Trigger - modifier only, no action on its own
        // (pressedChangedHandler left nil)

        // Right Trigger: set up with the sticks, the same on every platform

        // D-pad Up/Down: Speed control / LT+D-pad: Beam/Bomb/Det
        gamepad.dpad.up.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            if isShifted() {
                self?.executeCommand(.beamUp, withAim: false)
            } else {
                self?.executeCommand(.speedIncrease, withAim: false)
            }
        }
        gamepad.dpad.down.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            if isShifted() {
                self?.executeCommand(.beamDown, withAim: false)
            } else {
                self?.executeCommand(.speedDecrease, withAim: false)
            }
        }
        gamepad.dpad.left.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            if isShifted() {
                self?.executeCommand(.bomb, withAim: false)
            }
        }
        gamepad.dpad.right.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            if isShifted() {
                self?.executeCommand(.detOwn, withAim: false)
            }
        }

        // Menu button: the pause menu, in training and online
        gamepad.buttonMenu.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            self?.menuPressed()
        }
    }

    /// The Siri Remote can't fly, but its Menu button must still pause a
    /// mission in play (SSS-239). Without this the GCEventViewController
    /// swallows the press and only the TV's Home button gets out.
    private func setupRemoteMenu(_ controller: GCController) {
        guard !Self.canFly(controller), let remote = controller.microGamepad else { return }
        remote.buttonMenu.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            self?.menuPressed()
        }
    }

    /// Menu on a controller or the Siri Remote while a game has the input.
    private func menuPressed() {
        switch MenuPress.action(gameTakesInput: gameTakesInput) {
        case .pause:
            NotificationCenter.default.post(name: .pauseMenuRequested, object: nil)
        case .leaveToScreen:
            break
        }
    }

    #endif

    /// A and B work the refit picker while it is open on the Mac and iPad:
    /// A changes to the lit ship, B cancels (SSS-288). The other buttons
    /// are held off by KeymapController while it is open.
    private func refitPickerTook(_ button: ChordButton) -> Bool {
        let picker = RefitController.shared
        guard picker.isOpen else { return false }
        switch button {
        case .a: DispatchQueue.main.async { picker.choose() }
        case .b: DispatchQueue.main.async { picker.cancel() }
        default: break
        }
        return true
    }

    /// The online pause menu's Leave Game: the classic quit, as Menu used to send.
    func leaveOnlineGame() {
        executeCommand(.quitGame, withAim: false)
    }

    /// Default handlers for macOS and iOS, with left trigger chords as on tvOS
    private func setupDefaultHandlers(_ gamepad: GCExtendedGamepad) {
        // A, B, X - Torpedo, Laser, Shields; with LT held Plasma, Det
        // Enemy and Repair, as on tvOS (SSS-21)
        let faceButtons: [(GCControllerButtonInput, ChordButton, Command, Bool)] = [
            (gamepad.buttonA, .a, .fireTorpedo, true),
            (gamepad.buttonB, .b, .fireLaser, true),
            (gamepad.buttonX, .x, .toggleShields, false),
        ]
        for (button, chordButton, command, aimed) in faceButtons {
            button.pressedChangedHandler = { [weak self] _, _, pressed in
                guard pressed, let self else { return }
                if self.refitPickerTook(chordButton) { return }
                if let chord = self.leftTriggerChord.buttonPressed(chordButton) {
                    self.executeCommand(chord, withAim: LeftTriggerChord.needsAim(chordButton))
                } else {
                    self.executeCommand(command, withAim: aimed)
                }
            }
        }

        // Y Button - Toggle Cloak
        gamepad.buttonY.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            if let chord = self?.leftTriggerChord.buttonPressed(.y) {
                self?.executeCommand(chord, withAim: false)
            } else {
                self?.executeCommand(.cloak, withAim: false)
            }
        }

        // Left Shoulder - Decrease Speed
        gamepad.leftShoulder.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            if let chord = self?.leftTriggerChord.buttonPressed(.leftShoulder) {
                self?.executeCommand(chord, withAim: false)
            } else {
                self?.executeCommand(.speedDecrease, withAim: false)
            }
        }

        // Right Shoulder - Increase Speed
        gamepad.rightShoulder.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            if let chord = self?.leftTriggerChord.buttonPressed(.rightShoulder) {
                self?.executeCommand(chord, withAim: false)
            } else {
                self?.executeCommand(.speedIncrease, withAim: false)
            }
        }

        // Left Trigger - chord modifier (LT+A Plasma, LT+B Det Enemy, LT+X Repair, LT+Y Orbit,
        // LT+Shoulders Speed 0/Max, LT+D-pad Beam/Bomb);
        // Detonate Enemy Torps on release if no chord button was used
        gamepad.leftTrigger.pressedChangedHandler = { [weak self] _, _, pressed in
            if let command = self?.leftTriggerChord.triggerChanged(pressed: pressed) {
                self?.executeCommand(command, withAim: false)
            }
        }

        // Right Trigger: set up with the sticks, the same on every platform

        // D-Pad - alternative course input (handled in timer);
        // with LT held, Beam Up/Down, Bomb and Det Own, as on tvOS
        gamepad.dpad.valueChangedHandler = { [weak self] _, xValue, yValue in
            self?.inputState.dpadX = xValue
            self?.inputState.dpadY = yValue
        }
        let dpadChords: [(GCControllerButtonInput, ChordButton)] = [
            (gamepad.dpad.up, .dpadUp), (gamepad.dpad.down, .dpadDown),
            (gamepad.dpad.left, .dpadLeft), (gamepad.dpad.right, .dpadRight),
        ]
        for (button, chordButton) in dpadChords {
            button.pressedChangedHandler = { [weak self] _, _, pressed in
                guard pressed, let chord = self?.leftTriggerChord.buttonPressed(chordButton) else { return }
                self?.executeCommand(chord, withAim: false)
            }
        }

        // Menu - the pause menu, as on Apple TV; a second press closes it
        gamepad.buttonMenu.pressedChangedHandler = { _, _, pressed in
            guard pressed else { return }
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .pauseMenuRequested, object: nil)
            }
        }
    }

    // MARK: - Input Timer

    private func startInputTimer() {
        stopInputTimer()
        inputTimer = Timer.scheduledTimer(
            timeInterval: timerInterval,
            target: self,
            selector: #selector(processAnalogInput),
            userInfo: nil,
            repeats: true
        )
        inputTimer?.tolerance = timerInterval / 10.0
        if let timer = inputTimer {
            RunLoop.current.add(timer, forMode: .common)
        }
    }

    private func stopInputTimer() {
        inputTimer?.invalidate()
        inputTimer = nil
    }

    @objc private func processAnalogInput() {
        guard gameStateProvider?.gameState == .gameActive, gameStateProvider?.isPaused != true else {
            // Leaving the game or pausing closes the quick menu unused.
            if rightTrigger.isHeld { closeMenu() }
            return
        }

        // The refit picker (SSS-288) holds the ship in orbit: the left stick
        // or D-pad steps through the classes instead of steering. On Apple
        // TV the focus engine moves through them.
        if RefitController.shared.isOpen {
            if rightTrigger.isHeld { closeMenu() }
            inputState.currentAimLocation = nil
            #if !os(tvOS)
            RefitController.shared.stick(x: inputState.dpadActive ? inputState.dpadX : inputState.leftStickX)
            #endif
            return
        }

        // The quick menu (SSS-21): the right stick picks a wedge while the
        // left stick goes on steering below.
        updateMenu()

        // Process left stick for course setting
        if inputState.leftStickActive {
            setCourseFromStick(x: inputState.leftStickX, y: inputState.leftStickY)
        }
        #if !os(tvOS)
        // D-pad as alternative course input (tvOS uses D-pad for commands instead)
        // A held LT turns the D-pad into Beam/Bomb chords, so it doesn't steer
        if !inputState.leftStickActive && inputState.dpadActive && !leftTriggerChord.isHeld {
            setCourseFromStick(x: inputState.dpadX, y: inputState.dpadY)
        }
        #endif

        // Update aim location from right stick, unless it is picking in the menu
        if rightTrigger.isOpen {
            inputState.currentAimLocation = nil
        } else if inputState.rightStickActive {
            updateAimLocation()
        } else {
            inputState.currentAimLocation = nil
        }
    }

    // MARK: - Command Execution

    /// Execute a game command, optionally using the current aim direction
    private func executeCommand(_ command: Command, withAim: Bool) {
        guard gameStateProvider?.gameState == .gameActive else { return }

        let location: CGPoint?
        if withAim {
            location = calculateAimLocation()
        } else {
            location = nil
        }

        DispatchQueue.main.async { [weak self] in
            self?.keymapController?.execute(command, location: location)
        }
    }

    /// Set course based on stick direction
    private func setCourseFromStick(x: Float, y: Float) {
        let location = calculateTargetLocation(x: x, y: y)
        DispatchQueue.main.async { [weak self] in
            self?.keymapController?.execute(.setCourse, location: location)
        }
    }

    /// Calculate a target location based on stick input and player position
    private func calculateTargetLocation(x: Float, y: Float) -> CGPoint {
        let me = Universe.universe.me
        let player = Universe.universe.players[me]

        // Convert stick direction to a point offset from player position
        // Netrek uses screen coordinates (Y increases downward)
        // GameController: stick up = +Y, stick down = -Y
        // So we negate X to match screen orientation, Y maps directly
        let distance: Float = 5000.0 // Arbitrary distance for direction calculation
        let targetX = Float(player.positionX) + (x * distance)
        let targetY = Float(player.positionY) + (y * distance)

        return CGPoint(x: CGFloat(targetX), y: CGFloat(targetY))
    }

    /// Update the aim location from right stick
    private func updateAimLocation() {
        if inputState.rightStickActive {
            inputState.currentAimLocation = calculateTargetLocation(
                x: inputState.rightStickX,
                y: inputState.rightStickY
            )
        }
    }

    /// Calculate aim location for weapon firing
    private func calculateAimLocation() -> CGPoint {
        // While the quick menu is open the right stick is picking: aim
        // where it pointed as the menu opened, or straight ahead.
        if rightTrigger.isOpen {
            if let aim = menuAim {
                return calculateTargetLocation(x: Float(aim.dx), y: Float(aim.dy))
            }
            return aheadLocation()
        }

        // If right stick has active input, use that for aiming
        if inputState.rightStickActive {
            return calculateTargetLocation(
                x: inputState.rightStickX,
                y: inputState.rightStickY
            )
        }

        // Otherwise, use left stick direction or D-pad if active
        if inputState.leftStickActive {
            return calculateTargetLocation(
                x: inputState.leftStickX,
                y: inputState.leftStickY
            )
        }

        #if !os(tvOS)
        if inputState.dpadActive {
            return calculateTargetLocation(
                x: inputState.dpadX,
                y: inputState.dpadY
            )
        }
        #endif

        return aheadLocation()
    }

    /// A point straight ahead of the ship.
    private func aheadLocation() -> CGPoint {
        let me = Universe.universe.me
        let player = Universe.universe.players[me]

        // Player.direction is already in radians (Y up); reading it as a
        // 0-255 Netrek heading sent unaimed shots the same way every time.
        let heading = LockTargeting.heading(player.direction)
        let distance: Double = 5000.0
        let targetX = Double(player.positionX) + Double(heading.dx) * distance
        let targetY = Double(player.positionY) + Double(heading.dy) * distance

        return CGPoint(x: targetX, y: targetY)
    }
}

// MARK: - Right Trigger quick menu (SSS-21)

extension GameControllerManager {

    /// The Right Trigger moved, on any platform.
    fileprivate func rightTriggerChanged(_ value: Float) {
        let playing = gameStateProvider?.gameState == .gameActive && gameStateProvider?.isPaused != true
            && !RefitController.shared.isOpen
        guard playing || rightTrigger.isHeld else { return }
        switch rightTrigger.trigger(value, at: Date()) {
        case .firePlasma:
            executeCommand(.firePlasma, withAim: true)
        case .run(let command):
            executeRadialCommand(command)
            closeMenu()
        case .cancelled:
            closeMenu()
        case .opened, nil:
            break
        }
    }

    /// From the input timer: open the menu once RT is held long enough,
    /// then follow the right stick.
    fileprivate func updateMenu() {
        let x = inputState.rightStickX, y = inputState.rightStickY
        if rightTrigger.tick(at: Date(), stickX: x, stickY: y) == .opened {
            menuAim = recentAim()
            radialMenuActive = true
        }
        guard rightTrigger.isOpen else { return }
        if rightTrigger.stickMoved(x: x, y: y) {
            rumble.tick()
        }
        publishMenu(selection: rightTrigger.selection)
    }

    fileprivate func publishMenu(selection: RadialMenuCommand?) {
        // Refit says why not where it can't change ship (SSS-288), worked out
        // once as the wedge lights rather than on every tick.
        if selection == .refit && radialMenuSelection != .refit {
            refitBlockedWhenLit = RefitController.shared.blockedReason(builtInServer: gameStateProvider?.isLocalGame ?? false)
        }
        if radialMenuSelection != selection { radialMenuSelection = selection }
        let refitBlocked = selection == .refit ? refitBlockedWhenLit : nil
        let readout = RadialMenuReadout.text(selection: selection, target: selection.flatMap(targetName),
                                             refitBlocked: refitBlocked)
        if radialMenuReadout != readout { radialMenuReadout = readout }
    }

    fileprivate func closeMenu() {
        rightTrigger.reset()
        menuAim = nil
        if radialMenuActive { radialMenuActive = false }
        publishMenu(selection: nil)
    }

    /// The right stick now, or where it pointed in the last moment.
    fileprivate func recentAim() -> CGVector? {
        if inputState.rightStickActive {
            return CGVector(dx: CGFloat(inputState.rightStickX), dy: CGFloat(inputState.rightStickY))
        }
        if let recent = lastRightStickAim, Date().timeIntervalSince(recent.at) < Self.aimHoldsFor {
            return recent.aim
        }
        return nil
    }

    fileprivate func executeRadialCommand(_ command: RadialMenuCommand) {
        switch command {
        case .lockStarbasePlanet:
            guard let target = lockTarget() else { return }
            keymapController?.lock(onto: target)
        case .tractorOn, .pressorOn:
            guard gameStateProvider?.gameState == .gameActive, let id = beamTarget() else { return }
            keymapController?.beam(pressor: command == .pressorOn, at: id)
        default:
            executeCommand(command.gameCommand, withAim: false)
        }
    }

    /// The planet or starbase most nearly along the menu's aim; with no
    /// aim, the one most nearly ahead (SSS-211).
    fileprivate func lockTarget() -> LockTarget? {
        guard let me = Universe.universe.players[safe: Universe.universe.me] else { return nil }
        let aim = menuAim ?? LockTargeting.heading(me.direction)
        return LockTargeting.choose(fromX: Double(me.positionX), y: Double(me.positionY), aim: aim,
                                    among: LockTargeting.candidates())
    }

    /// The ship a tractor or pressor takes: the one along the menu's aim,
    /// else the nearest enemy in range.
    fileprivate func beamTarget() -> Int? {
        guard let me = Universe.universe.players[safe: Universe.universe.me] else { return nil }
        return BeamTargeting.choose(fromX: Double(me.positionX), y: Double(me.positionY), aim: menuAim,
                                    range: BeamTargeting.range(of: me.ship), among: BeamTargeting.candidates())
    }

    /// What the lit wedge would act on, for the line under the menu.
    fileprivate func targetName(for command: RadialMenuCommand) -> String? {
        let universe = Universe.universe
        switch command {
        case .tractorOn, .pressorOn:
            guard let id = beamTarget(), let ship = universe.players[safe: id] else { return nil }
            return Self.shipLabel(ship)
        case .lockStarbasePlanet:
            switch lockTarget() {
            case .planet(let id): return universe.planets.first { $0.planetId == id }?.name
            case .player(let id): return universe.players[safe: id].map(Self.shipLabel)
            case nil: return nil
            }
        default:
            return nil
        }
    }

    /// "R3 Cruiser (Hawke)": see `RadialMenuReadout.shipLabel`.
    fileprivate static func shipLabel(_ ship: Player) -> String {
        RadialMenuReadout.shipLabel(team: ship.team.letter, slot: ship.playerId,
                                    shipName: ship.ship?.shortName, playerName: ship.name)
    }

    #if DEBUG
    /// Screenshots: -showRadialMenu <wedge> (tractorOn, lockStarbasePlanet,
    /// none...) shows the menu with that wedge lit, a few seconds in, with
    /// -launchMission to put a game under it.
    fileprivate func showMenuForScreenshots() {
        let arguments = ProcessInfo.processInfo.arguments
        guard let flag = arguments.firstIndex(of: "-showRadialMenu"), arguments.indices.contains(flag + 1) else { return }
        let selection = RadialMenuCommand(rawValue: arguments[flag + 1])
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
            self.radialMenuActive = true
            self.publishMenu(selection: selection)
        }
    }
    #endif
}

/// A short tick on the controller's motors each time a new wedge lights,
/// on controllers with haptics (DualSense, Xbox and most MFi pads). The
/// on-screen controller and older pads have none, and it stays quiet.
final class ControllerRumble {
    private var engine: CHHapticEngine?
    private weak var controller: GCController?

    func attach(_ controller: GCController?) {
        engine?.stop()
        engine = nil
        self.controller = controller
    }

    func tick() {
        guard let controller else { return }
        if engine == nil {
            engine = controller.haptics?.createEngine(withLocality: .default)
            engine?.resetHandler = { [weak self] in try? self?.engine?.start() }
            try? engine?.start()
        }
        guard let engine else { return }
        let event = CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.6),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.8),
        ], relativeTime: 0)
        do {
            let player = try engine.makePlayer(with: CHHapticPattern(events: [event], parameters: []))
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            // No motors to spare: the highlight still shows the change.
        }
    }
}
