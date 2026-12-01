//
//  soundController.swift
//  Netrek
//
//  Created by Darrell Root on 3/13/19.
//  Copyright © 2019 Network Mom LLC. All rights reserved.
//

import Foundation
import SwiftUI
import AVFoundation

enum Sound: String, CaseIterable {
    case explosion = "399303__deleted-user-5405837__explosion-012.mp3"
    case torpedo = "175269__jonccox__gun-zap2.wav"
    case laser = "175265__jonccox__gun-thumper.wav"
    case plasma = "175267__jonccox__gun-plasma.wav"
    case detonate = "175270__jonccox__gun-zap.wav"
    // COW's TORP_HIT_SOUND and PLASMA_HIT_SOUND (SSS-360), played by GameSounds.
    case torpedoHit = "175266__jonccox__gun-spark.wav"
    case plasmaHit = "175262__jonccox__gun-cannon.wav"
    // Our own sounds (SSS-360), written by design/sounds/make_sounds.py.
    case redAlert = "parallax-red-alert.wav"
    case message = "parallax-message.wav"
    case enterShip = "parallax-enter-ship.wav"
    case selfDestruct = "parallax-self-destruct.wav"
    case shield = "parallax-shield.wav"
}

/// Plays a sound. SoundController is the real one; tests use a fake.
protocol SoundPlaying: AnyObject {
    /// `volume` is the sound's own loudness, 0 to 1, before the volume setting.
    func play(sound: Sound, volume: Float)
}

/// The players use the default audio session, so the iPad's mute switch,
/// the system volume and other apps' audio behave as they always have.
class SoundController: SoundPlaying {
    
    static let soundController = SoundController()
    
    let soundThreads = 8
    private let defaults: UserDefaults
    
    private var soundList: [Sound:[AVAudioPlayer]] = [:]
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        
        for soundCandidate in Sound.allCases {
            if let pathToSound = Bundle.main.url(forResource: soundCandidate.rawValue, withExtension: "") {
                var audioList: [AVAudioPlayer] = []
                for _ in 0..<soundThreads {
                    if let audioPlayer = try? AVAudioPlayer(contentsOf: pathToSound) {
                
                        audioPlayer.prepareToPlay()
                        audioList.append(audioPlayer)
                    }
                }
                soundList[soundCandidate] = audioList
            }
        }
    }
    public func play(sound: Sound, volume: Float) {
        // The volume setting (SSS-360), read each time so a change in
        // Settings applies to the next sound.
        let level = SoundVolume.playbackLevel(eventVolume: volume, percent: SoundVolume.percent(in: defaults))
        if level <= 0 { return }
        if let audioList = soundList[sound] {
            for soundNumber in 0 ..< audioList.count {
                if !audioList[soundNumber].isPlaying {
                    audioList[soundNumber].setVolume(level, fadeDuration: 0.0)
                    audioList[soundNumber].play()
                    return
                }
            }
        }
     }
}
