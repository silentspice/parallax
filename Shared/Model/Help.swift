//
//  Help.swift
//  Netrek2
//
//  Created by Darrell Root on 6/4/20.
//  Copyright © 2020 Darrell Root. All rights reserved.
//

import Foundation
import GameController
import NetrekProtocol

/// Which tips a device can show. Only the Mac, and an iPad with a hardware
/// keyboard, have keys to name (SSS-309).
enum TipPlatform {
    case mac, iPad, tv

    #if os(macOS)
    static let current = TipPlatform.mac
    #elseif os(tvOS)
    static let current = TipPlatform.tv
    #else
    static let current = TipPlatform.iPad
    #endif
}

class Help: ObservableObject {
    
    @Published var currentTip = Help.firstTip

    #if os(macOS)
    var tipCount = 0
    #elseif os(iOS) || os(tvOS)
    var tipCount = 4
    #endif

    /// How long a tip waits before it shows.
    var tipDelay: TimeInterval = 2.0

    /// Runs a queued tip after a delay. Tests replace it to run the tip at
    /// once, without waiting on the clock.
    var schedule: (TimeInterval, @escaping () -> Void) -> Void = { delay, work in
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// Bumped by every nextTip() and noTip(). A queued tip shows only if
    /// nothing came after it, so a tip asked for just before a game starts
    /// can't land on the tactical screen after noTip() cleared it (SSS-309).
    private(set) var generation = 0

    func nextTip() {
        tipCount += 1
        generation += 1
        let queued = generation
        schedule(tipDelay) { [weak self] in
            guard let self, self.generation == queued else { return }
            let tips = Help.tips
            if self.tipCount > 3 {
                self.currentTip = tips.randomElement()!
            } else {
                self.currentTip = tips[0]
            }
        }
    }

    /// Clears the tip now, and cancels one still waiting to show.
    func noTip() {
        generation += 1
        currentTip = ""
    }

    /// The first tip, shown before a game starts. It must match the Play menu.
    static func firstTip(on platform: TipPlatform) -> String {
        switch platform {
        case .mac:
            return """
                New here? Pick Tutorial in the Play menu to learn the controls.

                Left mouse button fires torpedoes.
                Right mouse button changes direction.
                Center mouse button fires lasers.
                Number keys change speed.
                s key toggles shields.
                """
        case .iPad, .tv:
            return "New here? Pick Tutorial in the Play menu to learn the controls."
        }
    }

    static let firstTip = firstTip(on: .current)

    /// Tips that name keys, mouse buttons, windows or the Mac's menus. The
    /// Apple TV and iPad have none of those, so they never show them; on the
    /// Apple TV "hit o to enter orbit" blinked over a mission start (SSS-309).
    static let keyboardTips = [
        """
        Left mouse button fires torpedoes.
        Right mouse button changes direction.
        Center mouse button fires lasers.
        """,
        """
        When orbiting a planet, use z to beam up armies and x to beam down armies.  You can carry 2 armies per kill.
        """,
        """
        T activates your tractor beam
        y activates your pressor beam
        """,
        """
        l locks onto a planet for direction and (once you get there) orbit.
        """,
        """
        If you are going speed 0-2 over a planet, you can hit o to enter orbit.
        """,
        """
        Hitting R will stop your ship, lower your shields, and improve your repair speed.
        """,
    ]

    /// Keyboard tips that name the Mac's own menus and windows. An iPad with a
    /// keyboard has no Game menu, Messages window or second map, so only the
    /// Mac shows these (SSS-326).
    static let macOnlyTips = [
        """
        You can turn off these hints in Game > Preferences.
        """,
        """
        You can map controls to different commands in Game > Preferences.
        """,
        """
        When switching windows, you must press the left mouse button to set the "window focus".
        """,
        """
        If "launch ship" does not work, check the Messages window.  You may need to switch teams.
        """,
        """
        Press i near a planet or ship on either map to show information about it.
        """,
    ]

    /// Tips for every platform, after the first.
    static let generalTips = [
        """
        Netrek is a team game.  Use team messages to play as a team.
        """
    ,
        """
        Check out Netrek documentation at
        https://www.netrek.org/
        """
    ,
        """
        Fuel is your friend.
        Conserve your fuel!
        """
    ,
        """
        a++ means that player a is carrying armies
        """
    ,
        """
        Agricultural planets create armies faster
        """
        ,
        """
        The object of the game is to capture all enemy planets.
        """
        ,
        """
        Netrek was originally implemented around 1990.  It is the original multiplayer Internet game.
        """
        ,
        """
        Orbit a planet with fuel to refuel faster
        """
        ,
        """
        Your ship repairs whenever shields are down.
        """
        ,
        """
        Orbit a planet with repair facilities to repair quickly
        """
        ,
        """
        Join the "netrek-forever" Google Group to receive notifications of recommended gametimes.
        """
        // The following tips come from the Windows client via Bill Balcerski
        ,
        """
        When you are low on planets, you should let the more experienced players pick the armies. Those should not be wasted.
        """
        ,
        """
        When you are in doubt, you should ask a Commodore, Rear Adm. or Admiral for advice.
        """
        ,
        """
        When your team has lots of armies, you should not be afraid to pick them. They'll get bombed anyway.
        """
        ,
        """
        Just because you carry armies, that doesn't mean you can't fight.
        """
        ,
        """
        The team that delivers the most armies wins.
        """
        ,
        """
        You should have flexible goals.
        """
        ,
        """
        Killing an opponent with a buddy is easier then doing it on your own.
        """
        ,
        """
        You should always go for the open planet when you are carrying.
        """
        ,
        """
        It's dangerous to underestimate opponents or overestimate teammates.
        """
        ,
        """
        Sometimes you just have to hope that they miss.
        """
        ,
        """
        You should not cloak in your own backfield; you will only fool your teammates.
        """
        ,
        """
        You should send a single distress call after you pick up armies to let your team know that you carry.
        """
        ,
        """
        Escorts should stay between the ogger and the carrier.
        """
        ,
        """
        You should never kill an ogger who is out of fuel or crippled.
        """
        ,
        """
        You should get near their planets.
        """
        ,
        """
        You should use the space people give away when running.
        """
        ,
        """
        You should think globally and act locally.
        """
        ,
        """
        You're not pac-man: do not eat the dots.
        """
        ,
        """
        You should always shoot at cloakers.
        """
        ,
        """
        You should watch the galactic map at all times.
        """
        ,
        """
        You should always tractor enemies off planets.
        """
        ,
        """
        You should never pass up an opportunity to bomb.
        """
        ,
        """
        You can't be everywhere at once.
        """
        ,
        """
        You should not fixate on one target.
        """
        ,
        """
        Planning is good, but opportunism is better.
        """
        ,
        """
        If an enemy is annoying you by what he is doing, you should consider adopting his strategy.
        """
        ,
        """
        You should not argue about which planet to take.
        """
        ,
        """
        Nobody completely understands the game. Certainly not you.
        """
        ,
        """
        You should not tell others what to do.
        """
        ,
        """
        You should fly at maximum warp to your destination unless you need to turn.
        """
        ,
        """
        "Shut up and play" often is a wise tactic.
        """
        ,
        """
        You should not waste your fuel firing torpedos that the enemy will dodge.
        """
        ,
        """
        Nobody can dodge lasers.
        """
        ,
        """
        Instead of flying in circles, you should stop and repair; you'll save fuel.
        """
        ,
        """
        You should do the easy things first.
        """
        ,
        """
        You should always shoot the escort first.
        """
        ,
        """
        You should try to fight past the enemy's front-line planets.
        """
        ,
        """
        Death is only a temporary setback.
        """
        ,
        """
        The lines are better than the dots, but the dots go farther.
        """
        ,
        """
        You should not keep beating your head against the same wall.
        """
        ,
        """
        You can run from multiple oggers almost as easily as from one.
        """
        ,
        """
        You should never go out to third space to escort.
        """
        ,
        """
        You can't make your teammates more clueful, no matter what you type.
        """
        ,
        """
        You should not chase ships. Be content to occupy the space they left you.
        """
        ,
        """
        You should not fly to lost plays. You're too late, do something more useful instead.
        """
        ,
        """
        If you carry armies, you should not go to the same planet another carrier on your team already called.
        """
        ,
        """
        You should not react to their game, but play your own game.
        """
        ,
        """
        Plasma is for twinks.
        """
        ,
        """
        You should use the dots to make your lines hit.
        """
        ,
        """
        You can fire torps in the path of your opponent to force them to slow down.
        """
        ,
        """
        If you laser every second you'll win most dogfights.
        """
        ,
        """
        All the experts fire their next laser right after the last laser died away for maximum efficiency.
        """
        ,
        """
        Lasers have a constant cycle time. Learn this and laser faster than your opponent.
        """
        ,
        """
        Skill does not equal clue.
        """
        ,
        """
        You should not celebrate dooshes when you are on the team that is cored.
        """
        ,
        """
        Cloaking does not make you invincible.
        """
        ,
        """
        Fuel is your friend. Treasure it.
        """
        ,
        """
        You can det for a carrier even if you are almost out of fuel.
        """
        ,
        """
        Detting only takes 100 fuel. Spending that 100 fuel on a det can make your carrier very happy.
        """
        ,
        """
        Dying is the fastest way of repairing and refueling.
        """
        ,
        """
        The best way to defend a starbase is to aggressively attack the enemy oggers.
        """
        ,
        """
        You should attack them. Yes, you.
        """
        ,
        """
        Buttorping is stupid, unless you are the carrier.
        """
        ,
        """
        Rank does not equal clue.
        """
        ,
        """
        You should 1) Maxwarp to the front. 2) Face forward. 3) Attack. 4) Do not buttorp. 5) Die. 6) Goto 1).
        """
        ,
        """
        Practice makes perfect.
        """
        ,
        """
        Game controllers supported! Connect a Bluetooth controller (Xbox, PlayStation, or MFI).
        Left stick steers, A fires torpedoes, B fires lasers, shoulders adjust speed.
        """
        ,
        """
        Nobody said this was easy.
        """
        ,
        """
        There is no I in team.
        """
        ,
        """
        It is always a good idea to fly into enemy space.
        """
        ,
        """
        You should never let an enemy CA live in your backfield.
        """
        ,
        """
        You should never chase a SC bomber with 0 kills. You can't catch it.
        """
        ,
        """
        If you feel useless, you can always grab a SC and start SC bombing. People will love you for it.
        """
        ,
        """
        When you are SC bombing, your job is not to engage enemy ships, but solely trying to bomb as many armies as possible.
        """
        ,
        """
        Starbases are not toys. Do not fly one if you do not know how to fly one. Ask your team if it's ok for you to try one out.
        """
        ,
        """
        If a starbase dies, it takes 30 minutes to get a new one. Ask your team if it's ok for you to try one out.
        """
        ,
        """
        Information is the most valuable commodity in netrek. Use the teamboard. Read it. Write to it.
        """
        ,
        """
        You should not be afraid to admit that you screwed up. Trust us, everyone else knows you did.
        """
        ,
        """
        Having a thick skin helps. Saying "sorry, I'm new" if you're being yelled at can work wonders.
        """
        ,
        """
        Everyone has a bad day, try not to take things personally.
        """
        ,
        """
        You should learn to recognize the good players by their login IDs and player handles. They are the best way to get better at this game. Watch them and/or talk to them.
        """
        ,
        """
        Dying is a good thing (in netrek anyways).
        """
        ,
        """
        If you are down to 5 planets or less, you should only bomb the planets outside of your core five. Let the more experienced players decide when to bomb the other ones.
        """
        ,
        """
        A cruiser (CA), can fly up to warp 9, has 10,000 fuel, 100 hull, 100 shields, 40 pt torps and can do up to 100 pt maximum laser damage.
        """
        ,
        """
        An assault ship (AS), can fly up to warp 8, has 6,000 fuel, 200 hull, 80 shields, 30 pt torps and can do up to 80 pt maximum laser damage.
        """
        ,
        """
        A battle ship (BB), can fly up to warp 8, has 14,000 fuel, 130 hull, 130 shields, 40 pt torps and can do up to 105 pt maximum laser damage.
        """
        ,
        """
        A scout (SC), can fly up to warp 12, has 5,000 fuel, 75 hull, 75 shields, 25 pt torps and can do up to 75 pt maximum laser damage.
        """
        ,
        """
        A destroyer (DD), can fly up to warp 10, has 7,000 fuel, 85 hull, 85 shields, 30 pt torps and can do up to 85 pt maximum laser damage.
        """
        ,
        """
        A starbase (SB), can fly up to warp 2, has 60,000 fuel, 600 hull, 500 shields, 30 pt torps and can do up to 120 pt maximum laser damage.
        """
        ,
        """
        Assault ships have the best cloaking capabilities in the game and are mainly used for taking heavily guarded planets.
        """
        ,
        """
        Battleships have the strongest fire power of non-star bases, but they must operate near a fuel planet to be effective.
        """
        ,
        """
        Cruisers are the most well rounded ship, having high firepower and good maneuverability.
        """
        ,
        """
        Destroyers are best used only by experienced players. In most situations, a cruiser is the right ship choice.
        """
        ,
        """
        Scouts offer the fastest speed and maneuverability, but are best used for bombing or taking. They are too brittle to be used for space controlling.
        """
        ,
        """
        Starbases are the strongest ships in terms of fire power and can only be killed by a concentrated team effort.
        """
        ,
        """
        Starbases can fire lasers more than twice as fast as any other ship.
        """
        ,
        """
        "To ogg" means, the process of cloaking and appearing adjacent to an enemy while firing torps and tractoring on to him, with the purpose to kill that player, without caring about dying in the process.
        """
        ,
        """
        "To doosh" means, killing an enemy ship which is carrying armies. People often yell "doosh!" after they kill a huge carrier.
        """
        ,
        """
        A "planet scum" is someone who only cares about taking planets so he gets good ratings. This often hurts the team because the wrong planets are taken, or the planets are taken with little armies and easily captured back.
        """
    ]

    /// Whether a device shows the keyboard tips: always on the Mac, never on
    /// the Apple TV, and on an iPad only with a hardware keyboard attached.
    static func showsKeyboardTips(on platform: TipPlatform, keyboardConnected: Bool) -> Bool {
        switch platform {
        case .mac: return true
        case .tv: return false
        case .iPad: return keyboardConnected
        }
    }

    /// The tips a device can show: its first tip, then the keyboard tips
    /// only where there is a keyboard, then the rest.
    static func tipList(on platform: TipPlatform, keyboardConnected: Bool) -> [String] {
        let keyboard = showsKeyboardTips(on: platform, keyboardConnected: keyboardConnected)
        let macOnly = platform == .mac ? macOnlyTips : []
        return [firstTip(on: platform)] + (keyboard ? keyboardTips : []) + macOnly + generalTips
    }

    /// This device's tips, asked each time so an iPad keyboard attached or
    /// removed mid-session counts.
    static var tips: [String] {
        tipList(on: .current, keyboardConnected: GCKeyboard.coalesced != nil)
    }
    
}
