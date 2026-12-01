//
//  RefitController.swift
//  Parallax
//
//  The ship picker behind the RT menu's Refit wedge and the Mac's refit
//  key (SSS-288). Refit at the right place opens it; elsewhere a line says
//  why (RefitRules). Picking a class sends the classic CP_REFIT and waits
//  for the server's answer: a refusal shows in plain words and the picker
//  stays open for another pick, the go-ahead closes it.
//
//  Input: on the Mac and iPad the game controller drives the picker through
//  GameControllerManager (stick or D-pad left and right, A to change, B to
//  cancel); a click or tap works too. On Apple TV the picker turns the
//  focus engine on (FlightControls), so the controller and the Siri Remote
//  move focus, A or select changes ship and B or Menu cancels.
//  While it is open nothing flies the ship: steering would break orbit.
//

import Foundation
import Combine
import NetrekProtocol

final class RefitController: ObservableObject {
    static let shared = RefitController()

    enum Phase: Equatable {
        case closed
        case choosing
        /// CP_REFIT sent for this class; waiting for the server.
        case asking(ShipType)
        /// The server said no, in plain words.
        case refused(String)
    }

    @Published private(set) var phase: Phase = .closed
    @Published private(set) var cursor = RefitPickerCursor(ships: [], current: nil)

    var isOpen: Bool { phase != .closed }

    /// How long a change takes on the classic server (50 updates), during
    /// which Refit isn't offered again.
    static let changeTakes: TimeInterval = 5
    /// With no answer by then, the picker closes.
    static let answerWithin: TimeInterval = 4

    /// Whether a game is on and not paused, which the picker needs.
    private weak var provider: (any GameStateProviding)?
    private var builtInServer = false
    private var stepper = StickStepper()
    private var messageWatch: AnyCancellable?
    private var watchTimer: Timer?
    private var answerDeadline: DispatchWorkItem?
    /// When the server last accepted a change.
    private var acceptedAt: Date?

    /// Shown when a pick could not be sent to the server.
    static let notSent = "Couldn't reach the server. Pick again."
    /// Sends CP_REFIT; false when nothing went out.
    private var send: ((ShipType) -> Bool)?

    init() {}

    // MARK: - What the client knows

    /// The player's ship as the client's universe has it now.
    func situation(builtInServer: Bool, in universe: Universe = .universe, now: Date = Date()) -> RefitSituation {
        guard let me = universe.players[safe: universe.me], me.slotStatus == .alive, let ship = me.ship else {
            return RefitSituation()
        }
        let limits = ShipLimits.of(ship, in: universe)
        func fraction(_ value: Int, of maximum: Int) -> Double {
            maximum > 0 ? Double(value) / Double(maximum) : 1
        }
        let recentlyChanged = acceptedAt.map { now.timeIntervalSince($0) < Self.changeTakes } ?? false
        return RefitSituation(
            alive: true,
            team: me.team,
            orbiting: me.orbit ? PlanetActions.nearestPlanet(to: me, in: universe).map(Self.refitPlanet) : nil,
            docked: me.docked,
            armies: me.armies,
            shieldFraction: fraction(me.shieldStrength, of: limits.maxShield),
            fuelFraction: fraction(me.fuel, of: limits.maxFuel),
            damageFraction: fraction(me.damage, of: limits.maxDamage),
            refitting: me.flags & Player.REFITTINGFLAG != 0 || recentlyChanged,
            builtInServer: builtInServer
        )
    }

    /// PLHOME in SP_PLANET's flags (classic struct.h).
    nonisolated static let homeFlag: UInt16 = 0x100

    /// The planet a ship in orbit circles (the nearest; planets sit far
    /// further apart than orbit), as the refit rules want it.
    nonisolated static func refitPlanet(_ planet: Planet) -> RefitPlanet {
        RefitPlanet(id: planet.planetId, homeFlag: planet.flags & homeFlag != 0, owner: planet.owner)
    }

    /// Why the Refit wedge can't open the picker here, or nil if it can.
    func blockedReason(builtInServer: Bool) -> String? {
        if case .unavailable(let reason) = RefitRules.availability(situation(builtInServer: builtInServer)) {
            return reason
        }
        return nil
    }

    // MARK: - Opening and closing

    /// Refit was picked: the picker, or a line saying why not.
    func open(keymap: KeymapController) {
        guard !isOpen else { return }
        let builtIn = keymap.gameStateProvider?.isLocalGame ?? false
        switch RefitRules.availability(situation(builtInServer: builtIn)) {
        case .unavailable(let reason):
            Universe.universe.gotMessage(reason + "\n")
        case .allowed(let ships):
            show(ships: ships, keymap: keymap, builtInServer: builtIn)
        }
    }

    private func show(ships: [ShipType], keymap: KeymapController?, builtInServer: Bool) {
        let current = Universe.universe.players[safe: Universe.universe.me]?.ship
        let provider = keymap?.gameStateProvider
        show(ships: ships, current: current, builtInServer: builtInServer, provider: provider) { [weak keymap] ship in
            keymap?.refit(to: ship) ?? false
        }
    }

    /// Opens the picker on `ships`, lit on `current`. `send` asks the
    /// server and says whether the packet went out.
    func show(
        ships: [ShipType],
        current: ShipType?,
        builtInServer: Bool,
        provider: (any GameStateProviding)?,
        send: @escaping (ShipType) -> Bool
    ) {
        self.provider = provider
        self.builtInServer = builtInServer
        self.send = send
        cursor = RefitPickerCursor(ships: ships, current: current)
        let input = GameControllerManager.shared.inputState
        stepper = StickStepper(startingAt: input.dpadActive ? input.dpadX : input.leftStickX)
        phase = .choosing
        startWatching()
    }

    func cancel() {
        close()
    }

    private func close() {
        phase = .closed
        stopWaiting()
        watchTimer?.invalidate()
        watchTimer = nil
    }

    /// Closes the picker when the ship can no longer change here: it left
    /// orbit, died, or the game ended or paused.
    private func startWatching() {
        watchTimer?.invalidate()
        watchTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.checkStillPossible()
        }
    }

    private func checkStillPossible() {
        guard provider?.gameState == .gameActive, provider?.isPaused != true else {
            close()
            return
        }
        // Once asked, the server decides; until then the client's rules.
        if case .asking = phase { return }
        if case .unavailable = RefitRules.availability(situation(builtInServer: builtInServer)) {
            close()
        }
    }

    // MARK: - Picking

    /// A step left or right from a controller.
    func move(by step: Int) {
        guard isOpen, step != 0 else { return }
        cursor.move(by: step)
        if case .refused = phase { phase = .choosing }
    }

    /// The picking stick or D-pad's left-right value, from the input timer.
    func stick(x: Float) {
        move(by: stepper.update(x))
    }

    /// A focus, hover or tap lit a ship.
    func select(_ ship: ShipType) {
        guard isOpen else { return }
        cursor.select(ship)
    }

    /// A key from the Mac's map with the picker open. Returns false for a
    /// key it leaves to the game (or the pause menu).
    @discardableResult
    func press(_ key: RefitMapKey) -> Bool {
        switch key {
        case .cancelPicker: cancel()
        case .choose: choose()
        case .move(let step): move(by: step)
        case .chooseShip(let ship):
            // A letter for a ship not offered here does nothing.
            guard isOpen, cursor.ships.contains(ship) else { return true }
            choose(ship)
        case .pauseMenu, .game: return false
        }
        return true
    }

    /// Change to `ship`, or the lit one: the classic CP_REFIT.
    func choose(_ ship: ShipType? = nil) {
        if case .asking = phase { return }
        guard isOpen, let ship = ship ?? cursor.ship else { return }
        cursor.select(ship)
        phase = .asking(ship)
        watchForAnswer()
        // Not sent (no connection, or paused): say so and stay open, rather
        // than wait for an answer that can't come.
        guard send?(ship) == true else {
            stopWaiting()
            phase = .refused(Self.notSent)
            return
        }
    }

    private func stopWaiting() {
        messageWatch = nil
        answerDeadline?.cancel()
        answerDeadline = nil
    }

    /// Reads each message that arrives until the server answers.
    private func watchForAnswer() {
        let universe = Universe.universe
        var seen = universe.messages.count
        messageWatch = universe.$messages
            .receive(on: DispatchQueue.main)
            .sink { [weak self] messages in
                guard let self else { return }
                let new = messages.count > seen ? Array(messages[seen...]) : []
                seen = messages.count
                if let reply = RefitRules.firstReply(in: new) {
                    self.answered(reply)
                }
            }
        answerDeadline?.cancel()
        let deadline = DispatchWorkItem { [weak self] in
            guard let self, case .asking = self.phase else { return }
            self.close()
        }
        answerDeadline = deadline
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.answerWithin, execute: deadline)
    }

    private func answered(_ reply: RefitReply) {
        guard case .asking = phase else { return }
        stopWaiting()
        switch reply {
        case .accepted:
            acceptedAt = Date()
            close()
        case .refused(let text):
            phase = .refused(text)
        }
    }

    #if DEBUG
    /// Screenshots and checks without a server's say: -showRefitPicker opens
    /// the picker a few seconds in, wherever the ship is, with
    /// -launchMission to put a game under it.
    func showForScreenshots() {
        guard ProcessInfo.processInfo.arguments.contains("-showRefitPicker") else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
            let keymap = GameControllerManager.shared.keymapController
            let builtIn = keymap?.gameStateProvider?.isLocalGame ?? true
            self.show(ships: RefitRules.flyable, keymap: keymap, builtInServer: builtIn)
            // Keep it up for the screenshot even away from home.
            self.watchTimer?.invalidate()
        }
    }

    /// Play-testing without hands on the controller: -refitTest flies to
    /// the home planet (a planet lock, which ends in orbit), then picks
    /// Refit as the RT menu does, asks for a Starbase (which the server
    /// refuses without kills), and then a Destroyer. Each step is logged.
    func runRefitTest() {
        guard ProcessInfo.processInfo.arguments.contains("-refitTest") else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { self.refitTestStep(0) }
    }

    private func refitTestStep(_ step: Int) {
        guard let keymap = GameControllerManager.shared.keymapController else { return }
        let universe = Universe.universe
        let builtIn = keymap.gameStateProvider?.isLocalGame ?? false
        let here = situation(builtInServer: builtIn)
        func next(_ step: Int, after delay: TimeInterval) {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { self.refitTestStep(step) }
        }
        switch step {
        case 0:
            NSLog("refitTest: away from home, Refit says: %@", blockedReason(builtInServer: builtIn) ?? "(opens)")
            keymap.execute(.speedSix, location: nil)
            if let home = RefitRules.homePlanetID(of: here.team) { keymap.lock(onto: .planet(home)) }
            next(1, after: 1)
        case 1:
            if blockedReason(builtInServer: builtIn) != nil {
                next(1, after: 1)
                return
            }
            let says = blockedReason(builtInServer: builtIn) ?? "(opens)"
            NSLog("refitTest: orbiting home planet %d, Refit says: %@", here.orbiting?.id ?? -1, says)
            keymap.execute(.refit, location: nil)
            NSLog("refitTest: picker open %d, ships %@", isOpen ? 1 : 0, cursor.ships.map(\.name).joined(separator: ","))
            next(2, after: 3)
        case 2:
            choose(.starbase)
            next(3, after: 2)
        case 3:
            NSLog("refitTest: after Starbase, phase %@", String(describing: phase))
            next(4, after: 3)
        case 4:
            choose(.destroyer)
            next(5, after: 2)
        default:
            let ship = universe.players[safe: universe.me]?.ship?.name ?? "none"
            NSLog("refitTest: after Destroyer, phase %@, ship now %@", String(describing: phase), ship)
        }
    }
    #endif
}
