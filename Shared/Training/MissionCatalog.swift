//
//  MissionCatalog.swift
//  Parallax
//
//  The mission list, progress, the ladder and Game Center, over whatever
//  the single-player provider supplies (SSS-334).
//

import Foundation
import Combine
import SwiftUI
import NetrekProtocol
import ParallaxMissions
import SinglePlayerAPI

// ClientMission and ObjectiveStatus live in the SinglePlayerAPI package (SSS-334).

// MARK: - Mission Progress (Client-Side Persistence)

struct ClientMissionProgress: Codable {
    var completedMissions: Set<String> = []
    var bestTimes: [String: TimeInterval] = [:]
    var bestDeathCounts: [String: Int] = [:]

    mutating func recordCompletion(missionID: String, time: TimeInterval, deaths: Int) {
        completedMissions.insert(missionID)
        if let existing = bestTimes[missionID] {
            bestTimes[missionID] = min(existing, time)
        } else {
            bestTimes[missionID] = time
        }
        if let existing = bestDeathCounts[missionID] {
            bestDeathCounts[missionID] = min(existing, deaths)
        } else {
            bestDeathCounts[missionID] = deaths
        }
    }

    /// Star rating for a mission's best-ever attempt. Used in the catalog row.
    func starRating(for missionID: String) -> Int {
        guard completedMissions.contains(missionID) else { return 0 }
        return Self.stars(forDeaths: bestDeathCounts[missionID] ?? 0)
    }

    /// Star rating for a specific run's death count. Used on the results
    /// screen so the award reflects the run the player just finished, not
    /// the historical best. 0 deaths = 3 stars; each death drops one star;
    /// reaching the failure boundary (typically 2) earns the minimum 1 star.
    static func stars(forDeaths deaths: Int) -> Int {
        switch deaths {
        case 0: return 3
        case 1: return 2
        default: return 1
        }
    }

    static let storageKey = "MissionProgress"

    func save(to defaults: UserDefaults = .standard) {
        do {
            let data = try JSONEncoder().encode(self)
            defaults.set(data, forKey: Self.storageKey)
        } catch {
            GameLogger.debug("Failed to save mission progress: \(error)", category: .gameState)
        }
    }

    static func load(from defaults: UserDefaults = .standard) -> ClientMissionProgress {
        guard let data = defaults.data(forKey: storageKey) else {
            return ClientMissionProgress()
        }
        do {
            return try JSONDecoder().decode(ClientMissionProgress.self, from: data)
        } catch {
            GameLogger.debug("Failed to load mission progress: \(error)", category: .gameState)
            return ClientMissionProgress()
        }
    }
}

// MARK: - Mission Catalog

@MainActor
class MissionCatalog: ObservableObject {

    /// Where progress and the Skirmish setup are kept; tests pass a scratch suite
    /// so they never read or write the player's real progress (SSS-217).
    private let defaults: UserDefaults

    /// Where missions, Skirmish and the tutorial come from (SSS-334).
    let provider: any SinglePlayerProvider

    /// With no provider given, the build's own: `makeSinglePlayerProvider()`
    /// from the ParallaxMissions package beside the repo (SSS-389).
    init(defaults: UserDefaults = .standard, provider: (any SinglePlayerProvider)? = nil) {
        self.defaults = defaults
        let provider = provider ?? makeSinglePlayerProvider()
        self.provider = provider
        availability = SinglePlayerAvailability(provider: provider)
        progress = ClientMissionProgress.load(from: defaults)
        skirmishConfig = SkirmishConfig.load(from: defaults)
    }

    @Published var missions: [ClientMission] = []

    /// What the Play menu, Controls, Settings, the Mac menus and the launch
    /// code offer with this provider: the one place they all read. The
    /// provider never changes, so it is worked out once.
    let availability: SinglePlayerAvailability

    /// Fill the list from the provider the first time a screen needs it.
    func loadMissions() {
        if missions.isEmpty { missions = provider.missions }
    }
    @Published var progress: ClientMissionProgress
    @Published var activeMission: ClientMission?
    @Published var missionStartTime: Date?

    /// Whether the one-time unlock is owned (SSS-328). Follows the store
    /// through `bind(to:)`; the rules that use it are in `MissionAccess`.
    @Published var isUnlockPurchased = false

    private var unlockObservation: AnyCancellable?
    private weak var observedStore: AnyObject?

    /// Follow a store's entitlement through its publisher, so the store keeps
    /// any number of other listeners. Binding the same store again does
    /// nothing; binding another store replaces the first.
    func bind(to store: any UnlockStoring) {
        if let observedStore, observedStore === store, unlockObservation != nil { return }
        observedStore = store
        isUnlockPurchased = store.isUnlocked
        unlockObservation = store.isUnlockedPublisher
            .sink { [weak self] value in self?.isUnlockPurchased = value }
    }

    /// Whether Intermediate is finished, for the non-blocking hint on the
    /// first Advanced mission's briefing (SSS-329 shows it).
    var hasFinishedIntermediate: Bool {
        MissionAccess.hasFinishedIntermediate(progress.completedMissions, ladder: ladder)
    }

    // MARK: - Locked paid missions (SSS-329)

    /// A locked paid mission whose briefing is open to read. It is not the
    /// active mission: nothing here starts a clock, a server or a play.
    @Published private(set) var previewMission: ClientMission?

    /// The mission the briefing screen shows: the one about to be played,
    /// or the locked one being read.
    var briefingMission: ClientMission? { activeMission ?? previewMission }

    /// The briefing on screen is read-only: Unlock in place of Launch Mission.
    var briefingIsPreview: Bool { activeMission == nil && previewMission != nil }

    /// Open a mission's briefing from its row. A purchase-locked mission
    /// opens to read only (`briefingIsPreview`); `startMission` still
    /// refuses it.
    func openBriefing(_ mission: ClientMission) {
        if startMission(mission) { return }
        activeMission = nil
        missionStartTime = nil
        previewMission = mission
    }

    /// The list with a header where the paid missions begin, until they are bought.
    var missionListRows: [MissionListRow] {
        MissionListRow.rows(missions: missions) { completionStatus($0) }
    }

    /// The first paid mission's briefing recommends Intermediate first when the
    /// player bought early (SSS-332). Advice only: the mission still plays.
    func showsIntermediateHint(for mission: ClientMission) -> Bool {
        mission.id == firstPaidMission?.id && isUnlockPurchased && !hasFinishedIntermediate
    }

    /// What the install remembers for the funnel events.
    var unlockRecord: UnlockFunnelRecord { UnlockFunnelRecord(defaults: defaults) }

    /// The briefing to open once the unlock is owned: the mission being read
    /// if the ladder has already reached it, else the first paid mission, which
    /// buying opens at once.
    func missionToOpenAfterUnlock() -> ClientMission? {
        if let previewed = previewMission {
            switch completionStatus(previewed) {
            case .available, .completed: return previewed
            case .locked, .purchaseLocked: break
            }
        }
        // From the results screen: the paid mission the finished one leads to.
        if let finished = activeMission, let next = nextRung(after: finished.id), next.isPaid {
            return next
        }
        return firstPaidMission
    }

    /// After a purchase or a restore on the offer card: on to the briefing,
    /// ready to launch. Does nothing without the unlock. The mission left
    /// behind is always ended properly, connected or not.
    func openBriefingAfterUnlock() {
        guard let mission = missionToOpenAfterUnlock(), canPlay(mission) else { return }
        if let gameStateManager, gameStateManager.gameState != .noServerSelected {
            // From the results screen the finished game is still connected;
            // the briefing shows once the disconnect lands.
            leave(to: .missionBriefing)
        } else {
            endMission()
            gameStateManager?.gameScreen = .missionBriefing
        }
        startMission(mission)
    }

    /// `first_paid_mission_started`, once per install, with how the player
    /// got the unlock.
    private func reportFirstPaidMission(_ mission: ClientMission) {
        guard mission.isPaid, isUnlockPurchased else { return }
        let record = unlockRecord
        guard !record.firstPaidMissionStarted else { return }
        record.firstPaidMissionStarted = true
        AppAnalytics.shared.track(.firstPaidMissionStarted(missionID: mission.id, via: record.acquisition))
    }

    // Dependencies
    weak var gameStateManager: GameStateManager? {
        didSet {
            // Every way out of a training game (Q, Game > Disconnect, the iPad
            // Leave button) comes back here, so the mission is ended properly.
            gameStateManager?.leaveTrainingMission = { [weak self] in self?.returnToMissionSelect() }
        }
    }
    weak var connectionManager: ServerConnectionManager?

    // Mission result state
    @Published var lastCompletionTime: TimeInterval = 0
    @Published var lastDeathCount: Int = 0
    /// Badges the last completed run earned for the first time (SSS-252).
    @Published var lastEarnedBadges: [MissionBadge] = []
    @Published var lastMissionCompleted: Bool = false

    /// Banner shown briefly over the game view before transitioning to results
    @Published var missionBannerText: String?

    /// The current objective for the HUD; nil outside a mission.
    @Published private(set) var objectiveStatus: ObjectiveStatus?
    /// Until when the "Clock restarted" notice shows.
    @Published private(set) var restartNoticeUntil: Date?
    /// How many objectives of the running mission are done (SSS-194). The
    /// tutorial's step triggers watch this.
    @Published private(set) var completedObjectiveCount = 0
    /// Until when the "Objective complete" notice shows.
    @Published private(set) var objectiveCompleteNoticeUntil: Date?
    /// The tutorial prompts for the running mission; nil when it has none (SSS-195).
    @Published private(set) var tutorial: TutorialProgress?
    /// Until when the tick for a finished tutorial step shows.
    @Published private(set) var tutorialStepDoneUntil: Date?

    func updateObjective(_ status: ObjectiveStatus?, at now: Date = Date()) {
        objectiveStatus = status
        if status?.restarted == true {
            restartNoticeUntil = now.addingTimeInterval(2)
        }
    }

    /// The embedded server finished objective `index`. Objectives are done
    /// in order, so the count is one past it.
    func objectiveCompleted(_ index: Int, at now: Date = Date()) {
        completedObjectiveCount = max(completedObjectiveCount, index + 1)
        objectiveCompleteNoticeUntil = now.addingTimeInterval(3)
    }

    func showsObjectiveCompleteNotice(at now: Date = Date()) -> Bool {
        guard let until = objectiveCompleteNoticeUntil else { return false }
        return now < until
    }

    /// The HUD's mission state, kept so a launch that starts nothing can
    /// put it back (the results screen shows it).
    private struct ObjectiveSnapshot {
        let status: ObjectiveStatus?
        let restartNoticeUntil: Date?
        let completedCount: Int
        let completeNoticeUntil: Date?
        let tutorial: TutorialProgress?
        let tutorialStepDoneUntil: Date?
    }

    private var objectiveSnapshot: ObjectiveSnapshot {
        ObjectiveSnapshot(status: objectiveStatus, restartNoticeUntil: restartNoticeUntil,
                          completedCount: completedObjectiveCount,
                          completeNoticeUntil: objectiveCompleteNoticeUntil,
                          tutorial: tutorial, tutorialStepDoneUntil: tutorialStepDoneUntil)
    }

    private func restore(_ snapshot: ObjectiveSnapshot) {
        objectiveStatus = snapshot.status
        restartNoticeUntil = snapshot.restartNoticeUntil
        completedObjectiveCount = snapshot.completedCount
        objectiveCompleteNoticeUntil = snapshot.completeNoticeUntil
        tutorial = snapshot.tutorial
        tutorialStepDoneUntil = snapshot.tutorialStepDoneUntil
    }

    /// Clear the HUD's mission state, and start the tutorial over if the
    /// mission has one.
    private func resetObjectives(for mission: ClientMission? = nil) {
        objectiveStatus = nil
        restartNoticeUntil = nil
        completedObjectiveCount = 0
        objectiveCompleteNoticeUntil = nil
        let steps = mission?.tutorialSteps ?? []
        tutorial = steps.isEmpty ? nil : TutorialProgress(steps: steps)
        tutorialStepDoneUntil = nil
    }

    /// Look at the ship and move the tutorial on when a step is done. The
    /// prompt overlay calls this several times a second during play.
    func updateTutorial(_ ship: ShipSnapshot, available: (ControlAction) -> Bool = { _ in true },
                        at now: Date = Date()) {
        guard var progress = tutorial, !progress.isFinished else { return }
        let step = progress.index
        if progress.update(ship, objectivesDone: completedObjectiveCount, available: available) {
            tutorialStepDoneUntil = now.addingTimeInterval(1.5)
            if let id = activeMission?.id {
                AppAnalytics.shared.track(.tutorialStepDone(missionID: id, step: step + 1))
            }
        }
        if progress != tutorial { tutorial = progress }
    }

    func showsTutorialStepDone(at now: Date = Date()) -> Bool {
        guard let until = tutorialStepDoneUntil else { return false }
        return now < until
    }

    func showsRestartNotice(at now: Date = Date()) -> Bool {
        guard let until = restartNoticeUntil else { return false }
        return now < until
    }

    func completionStatus(_ mission: ClientMission) -> MissionCompletionStatus {
        MissionAccess.status(missionID: mission.id,
                             isPaid: mission.isPaid,
                             opensOnPurchase: mission.isPaid && mission.id == firstPaidMission?.id,
                             unlockRequirement: mission.unlockRequirement,
                             completed: progress.completedMissions,
                             stars: progress.starRating(for: mission.id),
                             hasPurchase: isUnlockPurchased,
                             unlockEverything: MissionAccess.unlockEverythingFlag)
    }

    /// The one gate for playing: a purchase-locked mission never starts,
    /// whichever screen asks (a row, the briefing, Retry, the results'
    /// Next button, a launch argument).
    func canPlay(_ mission: ClientMission) -> Bool {
        completionStatus(mission) != .purchaseLocked
    }

    private func isLocked(_ mission: ClientMission) -> Bool {
        switch completionStatus(mission) {
        case .locked, .purchaseLocked: return true
        case .available, .completed: return false
        }
    }

    /// The one locked mission that tells the player what opens it: the first
    /// locked row after the last open one. Nil when nothing is locked or the
    /// requirement is not in the list. Unlock rules are not changed here.
    func unlockHint(for mission: ClientMission) -> String? {
        guard let index = missions.firstIndex(where: { $0.id == mission.id }),
              completionStatus(mission) == .locked,
              let lastOpen = missions.lastIndex(where: { !isLocked($0) }),
              index == lastOpen + 1,
              let requirement = mission.unlockRequirement,
              let previous = missions.first(where: { $0.id == requirement }) else { return nil }
        return "Finish \(previous.title) to unlock"
    }

    // MARK: - Skirmish (SSS-198)

    /// The last Skirmish setup, so the next one starts from it.
    @Published var skirmishConfig: SkirmishConfig {
        didSet { skirmishConfig.save(to: defaults) }
    }

    var isSkirmish: Bool { activeMission?.id == SkirmishConfig.missionID }

    /// Build the Skirmish from the setup screen and launch it straight away:
    /// there is no briefing to read.
    func launchSkirmish(_ config: SkirmishConfig) {
        skirmishConfig = config.valid
        guard let mission = provider.skirmishMission(skirmishConfig) else { return }
        launchMission(mission)
    }

    /// Where leaving a game goes: a Skirmish back to its setup, a mission to the list.
    private var screenAfterLeaving: GameScreen {
        isSkirmish ? .skirmishSetup : .missionSelect
    }

    @discardableResult
    func startMission(_ mission: ClientMission) -> Bool {
        guard canPlay(mission) else { return false }
        previewMission = nil
        activeMission = mission
        missionStartTime = Date()
        return true
    }

    /// Configure and launch a training mission on the embedded server.
    @discardableResult
    func launchMission(_ mission: ClientMission) -> Bool {
        guard canPlay(mission) else { return false }
        // What a launch that starts no game puts back (SSS-334): the
        // briefing it came from stays as it was.
        let before = (active: activeMission, preview: previewMission, start: missionStartTime,
                      objectives: objectiveSnapshot,
                      training: gameStateManager?.inTrainingMission,
                      ship: gameStateManager?.preferredShip, team: gameStateManager?.preferredTeam)
        // The clock starts at launch: completeMission needs it, and a launch
        // from the briefing after Restart Mission had none, so the mission
        // could never complete. It also keeps briefing time out of the score.
        previewMission = nil
        activeMission = mission
        missionStartTime = Date()
        resetObjectives(for: mission)
        gameStateManager?.inTrainingMission = true
        gameStateManager?.preferredShip = mission.shipType
        gameStateManager?.preferredTeam = mission.team
        if let connectionManager {
            let request: GameRequest = isSkirmish ? .skirmish(skirmishConfig) : .mission(id: mission.id)
            let started = connectionManager.connectToGame(request, provider: provider, events: MissionEvents(
                completed: { [weak self] deaths in self?.completeMission(deaths: deaths) },
                failed: { [weak self] deaths in self?.failMission(deaths: deaths) },
                progress: { [weak self] status in self?.updateObjective(status) },
                objectiveCompleted: { [weak self] index in self?.objectiveCompleted(index) }
            ))
            guard started else {
                activeMission = before.active
                previewMission = before.preview
                missionStartTime = before.start
                restore(before.objectives)
                gameStateManager?.inTrainingMission = before.training ?? false
                if let ship = before.ship { gameStateManager?.preferredShip = ship }
                if let team = before.team { gameStateManager?.preferredTeam = team }
                return false
            }
        }
        reportFirstPaidMission(mission)
        if isSkirmish {
            AppAnalytics.shared.track(.skirmishStarted(team: skirmishConfig.team, ship: skirmishConfig.ship,
                                                       enemies: skirmishConfig.enemies,
                                                       difficulty: skirmishConfig.difficulty))
        } else {
            AppAnalytics.shared.track(.missionStarted(missionID: mission.id))
        }
        return true
    }

    /// Waits for Retry's disconnect to land before launching again.
    private var relaunchAfterReset: AnyCancellable?

    /// Retry the current active mission from scratch (SSS-221). A mission
    /// can start only from .noServerSelected, and the disconnect reaches the
    /// game state a moment after resetConnection, through a Task. Launching
    /// straight away was refused, so Retry took two presses; now the launch
    /// waits for the disconnect. The results screen stays up meanwhile,
    /// because transitionToResults left it as the pending screen.
    func retryMission() {
        guard let mission = activeMission, let gameStateManager, canPlay(mission) else { return }
        guard gameStateManager.gameState != .noServerSelected else { launchMission(mission); return }
        relaunchAfterReset = gameStateManager.$gameState
            .first { $0 == .noServerSelected }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.relaunchAfterReset = nil
                self?.launchMission(mission)
            }
        connectionManager?.resetConnection()
    }

    /// Disconnect and return to the mission select screen (a Skirmish
    /// returns to its setup).
    func returnToMissionSelect() {
        leave(to: screenAfterLeaving)
    }

    /// Disconnect, end the mission and go to `screen`.
    func leave(to screen: GameScreen) {
        relaunchAfterReset = nil
        gameStateManager?.pendingGameScreen = screen
        connectionManager?.resetConnection()
        // Leave now, not when the built-in server's disconnect comes back
        // through a Task: on a busy main thread that took over half a
        // second, and Leave seemed to do nothing meanwhile (SSS-246). The
        // disconnect still lands later and is ignored then.
        gameStateManager?.newGameState(.noServerSelected)
        endMission()
    }

    // MARK: - The ladder (SSS-196)

    /// The tutorial missions in ladder order: those the provider gave
    /// tutorial steps (SSS-334). The open code names none of them.
    var tutorialMissions: [ClientMission] { ladder.filter(\.isTutorial) }

    /// The first paid mission, which buying opens at once; nil when none is paid.
    var firstPaidMission: ClientMission? { MissionAccess.firstPaidMission(in: ladder) }

    /// The results screen's line in place of Next, naming the first paid mission; nil with none (SSS-401).
    var unlockResultsLead: String? {
        firstPaidMission.map { UnlockCopy.resultsLead(firstPaidTitle: $0.title, paidCount: ladder.filter(\.isPaid).count) }
    }

    /// The missions in ladder order, from the provider if the list has not been shown yet.
    var ladder: [ClientMission] {
        missions.isEmpty ? provider.missions : missions
    }

    /// The mission that finishing `missionID` leads to, playable or not.
    private func nextRung(after missionID: String) -> ClientMission? {
        ladder.first { $0.unlockRequirement == missionID }
    }

    /// The mission the active one unlocks: the next rung of the ladder.
    var nextMission: ClientMission? {
        guard let id = activeMission?.id, let next = nextRung(after: id), canPlay(next) else { return nil }
        return next
    }

    /// The next rung exists but is a paid mission the player doesn't own, so
    /// `nextMission` is nil. The results screen can offer the unlock here
    /// instead of a Next button (SSS-329).
    var nextMissionNeedsPurchase: Bool {
        guard let id = activeMission?.id, let next = nextRung(after: id) else { return false }
        return !canPlay(next)
    }

    /// The active mission is the tutorial's last.
    var isLastTutorialMission: Bool {
        guard let id = activeMission?.id else { return false }
        return id == tutorialMissions.last?.id
    }

    /// From the results: on to the next mission's briefing.
    func goToNextMission() {
        guard let next = nextMission else { return }
        leave(to: .missionBriefing)
        startMission(next)
    }

    /// Disconnect and return to the briefing for the active mission. Lets the
    /// user re-read objectives before relaunching via the briefing's Launch button.
    /// activeMission is preserved; inTrainingMission goes false until relaunch.
    func returnToMissionBriefing() {
        guard activeMission != nil else { return }
        // A Skirmish has no briefing; restarting it goes back to its setup.
        guard !isSkirmish else { return returnToMissionSelect() }
        dropPendingResults()
        gameStateManager?.pendingGameScreen = .missionBriefing
        connectionManager?.resetConnection()
        gameStateManager?.inTrainingMission = false
        missionStartTime = nil
    }

    func completeMission(deaths: Int) {
        guard let mission = activeMission, let startTime = missionStartTime else { return }
        let time = Date().timeIntervalSince(startTime)
        lastCompletionTime = time
        lastDeathCount = deaths
        lastMissionCompleted = true
        let before = progress
        progress.recordCompletion(missionID: mission.id, time: time, deaths: deaths)
        lastEarnedBadges = MissionBadge.newlyEarned(before: before, after: progress, missions: ladder)
        progress.save(to: defaults)
        reportGameCenterProgress(missionID: mission.id, time: time, deaths: deaths)
        AppAnalytics.shared.track(.missionCompleted(missionID: mission.id, deaths: deaths, seconds: Int(time)))
        transitionToResults(bannerText: "Mission Complete!")
    }

    func failMission(deaths: Int) {
        guard let startTime = missionStartTime else { return }
        lastCompletionTime = Date().timeIntervalSince(startTime)
        lastDeathCount = deaths
        lastMissionCompleted = false
        lastEarnedBadges = []
        if let mission = activeMission {
            AppAnalytics.shared.track(.missionFailed(missionID: mission.id, deaths: deaths,
                                                     seconds: Int(lastCompletionTime)))
        }
        transitionToResults(bannerText: "Mission Failed")
    }

    /// How long "Mission Complete!" or "Mission Failed" shows before the
    /// results screen. Tests shorten it.
    var resultsBannerDuration: Duration = .seconds(3)

    /// Opens the results screen once the banner has shown.
    private var resultsAfterBanner: Task<Void, Never>?

    private func transitionToResults(bannerText: String) {
        withAnimation(.easeIn(duration: 0.4)) {
            missionBannerText = bannerText
        }
        let banner = resultsBannerDuration
        resultsAfterBanner?.cancel()
        resultsAfterBanner = Task { @MainActor [weak self] in
            try? await Task.sleep(for: banner)
            // Left while the banner showed: no results over the screen left to.
            guard let self, !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) {
                missionBannerText = nil
            }
            gameStateManager?.pendingGameScreen = .missionResults
            gameStateManager?.gameScreen = .missionResults
        }
    }

    /// The mission was left before its results opened (SSS-246).
    private func dropPendingResults() {
        resultsAfterBanner?.cancel()
        resultsAfterBanner = nil
        missionBannerText = nil
    }

    func endMission() {
        relaunchAfterReset = nil
        dropPendingResults()
        resetObjectives()
        gameStateManager?.inTrainingMission = false
        activeMission = nil
        previewMission = nil
        missionStartTime = nil
    }

    // MARK: - Game Center

    private func reportGameCenterProgress(missionID: String, time: TimeInterval, deaths: Int) {
        let gc = GameCenterManager.shared
        let missions = ladder
        // Only missions still in the list count toward the totals.
        let completed = progress.completedMissions.intersection(missions.map(\.id))

        // Leaderboards
        let ids = GameCenterIDs.current
        if let board = ids.missionsCompletedLeaderboard { gc.submitScore(completed.count, leaderboardID: board) }
        let totalStars = missions.reduce(0) { $0 + progress.starRating(for: $1.id) }
        if let board = ids.totalStarsLeaderboard { gc.submitScore(totalStars, leaderboardID: board) }
        func report(_ badge: MissionBadge, _ percent: Double) {
            if let id = ids.achievement(badge) { gc.reportAchievement(id: id, percentComplete: percent) }
        }

        // The finished mission's own badge (Survivor, Liberator,
        // Graduate) and Starbase Captain for any starbase mission.
        let finished = missions.first { $0.id == missionID }
        if let badge = finished?.badge, badge != .starbaseCaptain {
            report(badge, 100)
        }
        if finished?.shipType == .starbase {
            report(.starbaseCaptain, 100)
        }

        // Speed demon: any mission under 60s
        if time < 60.0 {
            report(.speedDemon, 100)
        }

        // Perfectionist: 3 stars on any mission
        if deaths == 0 {
            report(.perfectionist, 100)
        }

        // Difficulty tier achievements (incremental)
        let tiers: [(MissionDifficulty, MissionBadge)] = [
            (.beginner, .basicTraining), (.intermediate, .combatReady),
            (.advanced, .acePilot), (.expert, .expertTactician),
        ]
        for (difficulty, badge) in tiers {
            let tier = Set(MissionBadge.missionIDs(missions, difficulty: difficulty))
            guard !tier.isEmpty else { continue }
            let done = Double(completed.intersection(tier).count) / Double(tier.count) * 100
            report(badge, done)
        }

        // Fleet Commander and Flawless: every mission, done and with 3 stars
        guard !missions.isEmpty else { return }
        let total = Double(missions.count)
        let fleetDone = Double(completed.count) / total * 100
        report(.fleetCommander, min(fleetDone, 100))

        let threeStarCount = missions.map(\.id).filter { progress.starRating(for: $0) >= 3 }.count
        let flawlessDone = Double(threeStarCount) / total * 100
        report(.flawless, min(flawlessDone, 100))
    }
}

/// One line of the mission list (SSS-329).
enum MissionListRow: Identifiable {
    /// Where the paid missions begin, with how many there are.
    case unlockHeader(count: Int)
    /// A mission with its status, worked out once when the rows are built.
    case mission(ClientMission, status: MissionCompletionStatus)

    var id: String {
        switch self {
        case .unlockHeader: return "unlock-header"
        case .mission(let mission, _): return mission.id
        }
    }

    /// The missions in order, with one header above the first purchase-locked one.
    static func rows(missions: [ClientMission],
                     status: (ClientMission) -> MissionCompletionStatus) -> [MissionListRow] {
        let statuses = missions.map { ($0, status($0)) }
        let lockedCount = statuses.filter { $0.1 == .purchaseLocked }.count
        var rows: [MissionListRow] = []
        var headerPlaced = false
        for (mission, status) in statuses {
            if status == .purchaseLocked, !headerPlaced {
                rows.append(.unlockHeader(count: lockedCount))
                headerPlaced = true
            }
            rows.append(.mission(mission, status: status))
        }
        return rows
    }
}

/// What tapping a mission row does.
enum MissionRowAction: Equatable {
    /// Open the briefing, ready to launch.
    case play
    /// A paid mission without the unlock: open the briefing to read.
    case preview
    /// Waiting on the ladder: the row is inert.
    case none

    init(status: MissionCompletionStatus) {
        switch status {
        case .available, .completed: self = .play
        case .purchaseLocked: self = .preview
        case .locked: self = .none
        }
    }
}

enum MissionCompletionStatus: Equatable {
    /// Waiting on the ladder: finish the mission before it.
    case locked
    /// A paid mission without the unlock (SSS-328). Stars from before the
    /// purchase are still in `progress`.
    case purchaseLocked
    case available
    case completed(stars: Int)
}

/// The build's colour values (SSS-399): the studio package's palette, or the neutral one. This file is the
/// one that imports the private package, so the theme is read here. The palette is a constant that the
/// package gives without making a provider (which builds all 15 missions) and from any thread, so `current`
/// is not tied to the main actor, and the token statics in BrandColors can read it from anywhere.
enum BrandTheme {
    nonisolated static let current: BrandPalette = makeBrandPalette() ?? .neutral
}
