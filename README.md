# Parallax, the open-source client

A native Netrek client for Mac, iPad and Apple TV, written in Swift and SwiftUI.
[Netrek](https://www.netrek.org/) is the classic Internet team strategy game from 1989: two teams fight for control
of the galaxy with torpedoes, lasers and armies.

This repository is the source of the Parallax app's client. It grew from Darrell Root's open-source
[Swift Netrek](https://github.com/darrellroot/Netrek-SwiftUI) client. A build of it plays online on any classic
Netrek server, with the full controls (keyboard, mouse, touch and game controllers), the Ships, Controls and How to
Play screens, settings and credits.

It is not the whole App Store app. The missions, the tutorial and Skirmish are not part of the open-source build
(see "What stays private, and until when" below), so a build from this repository plays online only.

This is a published copy. The work happens in a private repository, and each release is copied here as one commit,
"Sync from Silent Spice, <date>". See [CONTRIBUTING.md](CONTRIBUTING.md) for how changes from outside come in.

## Building

You need a Mac with Xcode 26.2 or later.

```bash
git clone https://github.com/silentspice/parallax.git
git clone https://github.com/silentspice/NetrekServerLib.git
cd parallax
scripts/bootstrap.sh
open Parallax.xcodeproj
```

The project expects two folders beside it: `NetrekServerLib`, the game engine core, and `ParallaxMissions`. The
App Store build's `ParallaxMissions` is private, so `scripts/bootstrap.sh` writes an open-source stand-in for it: a
small package with no missions and placeholder art. If `NetrekServerLib` is missing, the script says how to get it
and stops. NetrekProtocol, the protocol package, comes by URL, so Xcode fetches it.

| Platform | Scheme | Destination |
|---|---|---|
| macOS | Parallax | My Mac |
| iPadOS | ParallaxIPad | iPad simulator or device |
| tvOS | ParallaxTVOS | Apple TV simulator or device |
| Tests | ParallaxCoreTests | My Mac |

From the command line:

```bash
xcodebuild build -scheme Parallax -destination 'platform=macOS'
xcodebuild test -scheme ParallaxCoreTests -destination 'platform=macOS'
```

To run a build on your own device, set your own team and bundle ID in `Config/Shared.xcconfig`. The open build
uses a placeholder bundle ID and no team. It sends no analytics (it has no analytics service to send to), does not use
Game Center, and reports nothing to anyone.

The `ParallaxMissionsAppTests` scheme needs the private package and does not build here. Tests in
`ParallaxCoreTests` that need the real missions skip themselves.

## How it fits together

- **[NetrekProtocol](https://github.com/silentspice/NetrekProtocol)** (MIT): the Netrek protocol, networking and
  the client game model, as a Swift package. Start there if you want to write your own client.
- **[NetrekServerLib](https://github.com/silentspice/NetrekServerLib)** (MIT): the game engine core, Darrell Root's
  Swift Netrek server rules with classic-rules fixes, and no networking.
- **This repository** (MIT): the app. `Shared/` holds the code all three platforms use; `ParallaxMacOS/`,
  `ParallaxiPad/` and `ParallaxTVOS/` hold each platform's own. `Packages/SinglePlayerAPI` is the seam the
  missions plug into; the open build fills it with the empty stub that `scripts/bootstrap.sh` puts beside the repo.

`docs/ARCHITECTURE.md` describes the code in more depth, and `scripts/export/manifest.txt` lists
which files this repository holds.

## What stays private, and until when

These parts of the App Store app are not published yet:

- the missions, the tutorial, Skirmish, and the mission engine and robots that run them;
- the studio's own art and look for Parallax: the app icon, the wordmark, the achievement badge images and the
  studio's colour values.

The screens that show these, such as the cockpit cards, the starfield, the ship introductions and the mission
screens, are code in this repository. A build from this repository shows them with neutral placeholders.

We plan to publish them around three years after Parallax 1.0, so about December 2029, or sooner if Parallax
leaves the App Store for 12 months: the code under the MIT License and the art under Creative Commons Attribution
(CC BY). This is our plan, not a binding commitment.

Sound packs bought from other makers are not part of that plan: their licences forbid sharing the files.

## Licence

- The code is under the [MIT License](LICENSE). Every file that began in Darrell Root's client keeps its
  "Created by Darrell Root" header.
- The ship outlines are under CC BY 4.0: "Parallax ship outlines by Silent Spice, CC BY 4.0". The Federation ships
  are drawn by a script; the Roman, Kazari, Orion and Independent ships began as AI images that were traced into
  outlines. See [design/ships/LICENSE.md](design/ships/LICENSE.md).
- The Classic ship art and the sounds are under their makers' terms: the MacTrek icons by Judith Lukassen
  (Artistic License), the Gytha icons by Pascal Gagnon (CC BY 2.0 France), and sounds from freesound.org (CC BY
  3.0). The five sounds made for Parallax are under CC BY 4.0, like the ship outlines.
- The COW Netrek client's copyright notices are in NetrekProtocol's ported files and its README, and the app shows
  them on its Credits screen.
- The Parallax name and icon are not licensed for forks. See [TRADEMARKS.md](TRADEMARKS.md).

[NOTICE.md](NOTICE.md) lists every file that is not under the MIT License, and the credits each licence asks for.

## Thanks

To Darrell Root, who wrote the Swift Netrek client and server this grew from and released them under the MIT
License. To James Cameron (Quozl) and everyone who keeps the COW client, the servers and netrek.org going. And to
everyone who has played, written or run Netrek since 1989.
