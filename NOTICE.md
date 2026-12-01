# Notices

What each part of this repository is under, and the credits its licences ask for. The app shows the same credits
and licence texts on its Credits screen (`Shared/Views/CreditsView.swift`, `OpenSourceNotices.swift` and
`ArtLicenceNotices.swift`).

## The code: MIT

The code, its tests, scripts and documents are under the MIT License in `LICENSE`, unless a section below says
otherwise. Some files keep the "All rights reserved." line from their original Xcode file headers; those files are
still covered by the MIT License in `LICENSE`.

Parallax grew from Darrell Root's Swift Netrek client (https://github.com/darrellroot/Netrek-SwiftUI, MIT License,
Copyright (c) 2020 Darrell Root). The files that began there keep their "Created by Darrell Root" headers. His
licence notice, word for word, is in `scripts/licenses/darrellroot-mit.txt`.

The planet icons in the `Assets.xcassets` catalogs (`planet-*.imageset`) came with his client. He made them from
screenshots of the COW Netrek client of the 1990s, and they are under his MIT License.

The placeholder art in `scripts/stub-ParallaxMissions/Assets` is drawn by `scripts/make_placeholder_art.py` and is
under the MIT License with the rest of the code.

## Packages the app builds with

These are not in this repository. Xcode fetches them, or `scripts/bootstrap.sh` tells you where to get them. Each
carries its own licence, and the app shows each one on its Credits screen.

- **NetrekProtocol** (https://github.com/silentspice/NetrekProtocol), MIT License: the Netrek protocol,
  networking and client game model. Its RCD distress code holds code and texts from the COW Netrek client
  (https://github.com/quozl/netrek-client-cow); COW's copyright notices are in the ported files and in that
  package's README, and the app repeats them on its Credits screen.
- **NetrekServerLib** (https://github.com/silentspice/NetrekServerLib), MIT License: the game engine core. It grew
  from Darrell Root's Swift Netrek server (https://github.com/darrellroot/netrek-server-swift, MIT License). Some
  of its rules follow the classic Vanilla server (https://github.com/quozl/netrek-server); as a precaution it carries
  that server's copyright.h and copyright2.h notices in its NOTICE.md, and the app repeats them on its Credits
  screen.
- **SwiftCrypto** (https://github.com/apple/swift-crypto) and **SwiftLog** (https://github.com/apple/swift-log),
  Apache License 2.0, used by the engine.

## Ship outlines: CC BY 4.0

Parallax ship outlines by Silent Spice, CC BY 4.0.

The ship outlines are CC BY 4.0 from the public release of Parallax 1.0. The files: `design/ships` (the traces,
the ship pictures and the scripts that draw them) and the path data in `Shared/Views/Brand/ShipArtPaths.swift`,
`Shared/Views/Brand/ShipSilhouettes.swift` and `Shared/Views/Brand/ParallaxShipShapes.swift`. The licence is
Creative Commons Attribution 4.0 International (https://creativecommons.org/licenses/by/4.0/legalcode). See
`design/ships/LICENSE.md`.

The Federation ships are drawn by `design/ships/fed_family.py`. The Roman, Kazari, Orion and Independent ships began
as AI images (made with Gemini) that were traced into outlines and cleaned up by hand.

## Classic ship art: Artistic License and CC BY 2.0 France

`Shared/ClassicShips.xcassets` holds the optional Classic ship art. It is not under the MIT License:

- `mactrek-outlinefleet-*` and `mactrek-redfleet-*` (Federation, Independent and Roman): the MacTrek ship icons
  by Judith Lukassen, from the MacTrek client by Chris and Judith Lukassen, under the Artistic License.
- `kli-*` and `ori-*` (Kazari and Orion): ship icons by Pascal Gagnon ("defcom"), from the Gytha client by James
  Cameron, under Creative Commons Attribution 2.0 France (https://creativecommons.org/licenses/by/2.0/fr/). Credit
  Pascal Gagnon and pass these terms on if you use them.

The full terms are in `Shared/ClassicShips-LICENSE.md`.

## Sounds

`Shared/Sounds` holds the game sounds. They are not under the MIT License:

- six sounds from the "Dartoxian Space Weapons" set by jonccox, and one explosion by "Teenke", from freesound.org,
  under Creative Commons Attribution 3.0 (https://creativecommons.org/licenses/by/3.0/);
- five sounds made for Parallax (`parallax-*.wav`), under CC BY 4.0 like the ship outlines: "Parallax sounds by
  Silent Spice, CC BY 4.0".

Each file's credit is in `Shared/Sounds/LICENSE.md`.

## Third-party files, one by one

Title, author, source and licence (TASL) for every file in this repository that someone outside the studio made,
and for the studio's own sounds.
Checked 2026-11-23; the freesound licences were read again from each sound's page that day.

| Files | Title | Author | Source | Licence |
|---|---|---|---|---|
| `Shared/ClassicShips.xcassets/mactrek-outlinefleet-*`, `mactrek-redfleet-*` (12 pictures) | MacTrek 1.5 ship icons (outline fleet and red fleet) | Judith Lukassen (art); MacTrek Copyright (c) 2008 Chris Lukassen | https://sourceforge.net/projects/mactrek/ | Artistic License (the original 1.0 wording, as MacTrek's `licence.rtf` gives it), full text in `Shared/ClassicShips-LICENSE.md` |
| `Shared/ClassicShips.xcassets/kli-*`, `ori-*` (12 pictures) | Gytha ship icons, Kazari and Orion | Pascal Gagnon ("defcom") | Gytha client by James Cameron, https://github.com/quozl/gytha | CC BY 2.0 France ("Paternité 2.0 France"), https://creativecommons.org/licenses/by/2.0/fr/ |
| `Shared/Sounds/175262__jonccox__gun-cannon.wav` | Gun_Cannon.wav | jonccox | https://freesound.org/s/175262/ | CC BY 3.0, https://creativecommons.org/licenses/by/3.0/ |
| `Shared/Sounds/175265__jonccox__gun-thumper.wav` | Gun_Thumper.wav | jonccox | https://freesound.org/s/175265/ | CC BY 3.0 |
| `Shared/Sounds/175266__jonccox__gun-spark.wav` | Gun_Spark.wav | jonccox | https://freesound.org/s/175266/ | CC BY 3.0 |
| `Shared/Sounds/175267__jonccox__gun-plasma.wav` | Gun_Plasma.wav | jonccox | https://freesound.org/s/175267/ | CC BY 3.0 |
| `Shared/Sounds/175269__jonccox__gun-zap2.wav` | Gun_Zap2.wav | jonccox | https://freesound.org/s/175269/ | CC BY 3.0 |
| `Shared/Sounds/175270__jonccox__gun-zap.wav` | Gun_Zap.wav | jonccox | https://freesound.org/s/175270/ | CC BY 3.0 |
| `Shared/Sounds/399303__deleted-user-5405837__explosion-012.mp3` | explosion_012.mp3 | "Teenke" (freesound account since deleted, shown as deleted_user_5405837) | https://freesound.org/s/399303/ | CC BY 3.0 |
| `Shared/Sounds/parallax-*.wav` (5) | Parallax sounds | Silent Spice | made by `design/sounds/make_sounds.py` | CC BY 4.0, https://creativecommons.org/licenses/by/4.0/ |
| `planet-*.imageset` in the three `Assets.xcassets` catalogs | Planet icons | Darrell Root | https://github.com/darrellroot/Netrek-SwiftUI | MIT License, Copyright (c) 2020 Darrell Root |

The files that began in Darrell Root's client keep their headers, including the older "Network Mom LLC" ones; his
client's licence is the MIT License above.

## The Parallax name and icon

Silent Spice LLC's, and not licensed. The name, the app icon and the wordmark are not covered by any licence here. See `TRADEMARKS.md`.
The ship in the app icon is the Federation Cruiser outline, which is in this repository under CC BY 4.0 like the
other ship outlines (see "Ship outlines" above). That licence covers the outline only: the Parallax app icon as a
whole, and its use as a mark, is a trademark of Silent Spice LLC, is not in this repository and is not licensed.
The achievement badges and the launch mark are not in this repository either.
