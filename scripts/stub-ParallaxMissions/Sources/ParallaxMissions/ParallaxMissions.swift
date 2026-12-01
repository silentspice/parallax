//
//  ParallaxMissions.swift
//  ParallaxMissions (open-source stub)
//
//  The one function the app calls. Here it returns a provider with no
//  missions, no tutorial missions and no Skirmish, so the app offers Play
//  Online and How to Play and says the rest is not in this build.
//

import SinglePlayerAPI

@MainActor
public func makeSinglePlayerProvider() -> any SinglePlayerProvider {
    NoSinglePlayerProvider()
}
