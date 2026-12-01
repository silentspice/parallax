# Architecture

This page describes how the Parallax client's code is laid out and how a game runs through it. The README's "How
it fits together" section gives the big picture; this page goes one level deeper. For building and running, see
the README.

## The pieces

Parallax is one Xcode project, `Parallax.xcodeproj`, with three apps (Mac, iPad and Apple TV) that share most of
their code. It builds on these packages:

- **NetrekProtocol** (MIT, fetched by URL, 0.4.x): the Netrek protocol, the network connections, the metaserver
  list and the client game model (`Universe`). The app never parses a packet itself.
- **NetrekServerLib** (MIT, a local package at `../NetrekServerLib`): the game engine core, with no networking. It
  grew from Darrell Root's Swift Netrek server. The apps do not link it directly; the single-player package does,
  and so does the `ParallaxCoreTests` target, which checks the app's tables against the engine's.
- **ParallaxMissions** (a local package at `../ParallaxMissions`): the missions, the tutorial and Skirmish, with
  the robots and the built-in server that run them. The App Store build's copy is private. The open build uses the
  stub that `scripts/bootstrap.sh` writes there (see "Single-player" below).
- **SinglePlayerAPI** (in this repository, `Packages/SinglePlayerAPI`): the seam between the app and
  ParallaxMissions. It depends on NetrekProtocol only.

## Repository layout

| Folder | What it holds |
|---|---|
| `Shared/` | Code and resources all three apps use. |
| `ParallaxMacOS/` | The Mac app: its entry point (`ParallaxApp.swift`), menus (`ParallaxCommands.swift`), windows and views, the keymap, login and preferences controllers. |
| `ParallaxiPad/` | The iPad app: entry point, touch controls, the in-game HUD, server and team screens. |
| `ParallaxTVOS/` | The Apple TV app: entry point, controller event handling, server and team screens. |
| `ParallaxCoreTests/` | The main test suite. It runs on the Mac. |
| `ParallaxTestSupport/` | Fakes and fixtures shared by the test targets. |
| `ParallaxTests/`, `ParallaxiPadTests/`, `ParallaxTVOSTests/`, `ParallaxTVOSUITests/` | Older, smaller test targets. |
| `Packages/SinglePlayerAPI/` | The single-player seam, as a Swift package with its own tests. |
| `Config/` | `Shared.xcconfig`: version numbers, and identity settings with neutral placeholders. |
| `scripts/` | `bootstrap.sh` and the stub it copies (`stub-ParallaxMissions/`), the export manifest and check (`export/`), the script that writes the Credits licence texts, and the placeholder art script. |
| `design/` | Sources for open art: the ship outlines and their tracing scripts (`design/ships`), and the script that writes Parallax's own sounds (`design/sounds`). |
| `docs/` | This page, notes on the reasons a server gives for ending a game, and SwiftLint setup. |

The main folders inside `Shared/`:

| Folder | What it holds |
|---|---|
| `Managers/` | `ServerConnectionManager`, `GameStateManager`, `GameTimerManager`, `WindowManager`, `GameCenterManager`. |
| `Model/` | What the app adds on top of NetrekProtocol's model: player names, chat safety, robot detection, lost-server reasons, help text, and `StudioConfig`. |
| `ViewModels/` | View models for the galactic map, messages and statistics, made by `ViewModelFactory`. |
| `Protocols/` | Small protocols (`PlayerProviding`, `GameStateProviding`, `GameCommandExecuting` and others) so views and tests don't depend on concrete types. |
| `Metal/` | The tactical map's renderer. |
| `Views/` | SwiftUI screens used by more than one app: login, Play menu, settings, help, credits, mission screens, pause menu. `Views/Brand/` holds the colour tokens, ship outlines and cockpit cards. |
| `Controllers/` | Game controller input, the right trigger quick menu, the iPad's on-screen control rules, refit and lock targeting. |
| `SinglePlayer/` | What the app offers for the single-player provider it has. |
| `Training/` | The app's side of missions: catalog and progress, access rules, badges, difficulty, ship introductions, tutorial prompts. |
| `Store/` | The in-app purchase that unlocks paid missions. |
| `Analytics/` | The app's events and the seam they go through. |
| `Sounds/`, `ShipArt/`, `ClassicShips.xcassets` | Sounds, the ship art sets, and the Classic ship pictures. |
| `Global/`, `Constants/`, `Enumerations/`, `Extensions/`, `Mocks/`, `Previews/` | Logging and globals, shared constants, small enums, extensions, and mock objects for SwiftUI previews. |

## Targets, schemes and platforms

| Scheme | Builds | Runs on |
|---|---|---|
| `Parallax` | the Mac app | macOS 26.0 or later |
| `ParallaxIPad` | the iPad app (iPad only) | iPadOS 26.2 or later |
| `ParallaxTVOS` | the Apple TV app | tvOS 26.2 or later |
| `ParallaxCoreTests` | the main tests, hosted by the Mac app | macOS |
| `ParallaxMissionsAppTests` | tests that live in the private package | does not build here |

The Mac and iPad targets list the `Shared/` files they compile one by one, so a new shared file has to be added to
each app that needs it. The Apple TV target and the newer test targets also take whole folders.

`Config/Shared.xcconfig` is the base configuration for every target. It sets `MARKETING_VERSION` and
`CURRENT_PROJECT_VERSION`, and the identity settings: bundle ID, display name, team, Game Center prefix, support
addresses, unlock product ID and entitlements files. The open build's values are placeholders (bundle ID
`org.example.netrek-client`, no team, no Game Center). Its last line includes the studio's own settings from
`../ParallaxMissions/Config/Studio.xcconfig` when that file exists; the stub's copy is empty. The values go into
each app's Info.plist and `StudioConfig` reads them at run time, so a build with no studio settings has Game
Center and chat reports turned off.

## How an online game runs

**Finding a server.** `ServerConnectionManager` owns a NetrekProtocol `MetaServer`, pointed at
`metaserver.netrek.org` with `metaserver2.netrek.org` as backup, and the apps list its servers. A player can also
type a server's address.

**Connecting.** `ServerConnectionManager.playOnline(hostname:)` asks for a player name first if needed
(`LoginInformationController`), then opens a NetrekProtocol `TcpReader`. Each connection gets its own callback
object, and the manager ignores callbacks from a connection it has already closed, so late bytes from an old
server can't reach the next game. Incoming bytes go to NetrekProtocol's `PacketAnalyzer`, which decodes them and
updates `Universe.universe`. Outgoing packets are built with NetrekProtocol's `MakePacket` and sent through the
manager's `send(content:)`. The client tells the server which features it supports, such as `SHIP_CAP` and
`RC_DISTRESS` (distress calls, which the app words itself).

**Game state.** `GameStateManager` holds the connection state (`GameState`: no server, server selected,
connected, slot found, login accepted, game active) and the screen to show (`GameScreen`). The apps pick their
screen from `gameScreen`. `Shared/Model/UniverseEvents.swift` turns NetrekProtocol's universe events into sounds
and state changes.

**The clock.** `GameTimerManager` ticks `UPDATE_RATE` times a second (20, set in `Shared/Global/Globals.swift`).
Each tick it checks for a silent server, runs the keymap's per-tick check, plays event sounds, and sends the
`CP_UPDATES` keepalive every 100 ticks.

**Wiring.** Each app's `ParallaxApp.swift` creates the managers as `@StateObject`s, connects them to each other,
and passes them down as environment objects. There is no dependency container.

## Drawing the game

**The tactical map** is drawn with Metal. `MetalTacticalView` wraps an `MTKView` (AppKit on the Mac, UIKit on iPad
and Apple TV) at up to 60 frames a second. `MetalTacticalRenderer` reads `Universe.universe` each frame and draws
planets, ships, shields, labels and weapons as instanced shapes and sprites. Around it:

- `TextureAtlas` packs ship pictures, planet images, the shield ring and text glyphs into one texture.
- `StarField` draws a scrolling three-layer star background.
- `ParticleSystem` makes explosions, detonations and engine trails.
- `BloomPass` adds a glow to bright things after the main pass.
- `TacticalMarks` holds the rules for the detonate circle and the lock marker, which the renderer draws.
- `Shaders.metal` holds the shaders.

**The galactic map** is SwiftUI. On the Mac, `StrategicView` draws it in a `Canvas` (`GalacticMapCanvas`), in the
game window or in a window of its own. On iPad and Apple TV the tactical view puts markers at its edge for planets
and players off screen (`IosPlanetStrategicView`, `IosPlayerStrategicView`), and `Shared/Views/MiniMap.swift` draws
a small galaxy map in a corner.

**Mac windows.** The game window (`EverythingView`) holds the maps, messages and status. The Galactic Map,
Messages, Planet List, Ranks and Keyboard Controls can also open in windows of their own.

## Input

All three apps turn input into game commands through `KeymapController`, which sends the packets. It lives in
`ParallaxMacOS/Controllers/` but is compiled into every app.

- **Mac:** keyboard, and mouse over the map (`PointingView.swift`), with the classic Netrek keys. Game controllers
  work too.
- **iPad:** an on-screen controller. `OnScreenControllerHost` runs Apple's `GCVirtualController` out of sight and
  `OnScreenControlsView` draws the sticks and buttons, so the app sees an ordinary game controller.
  `InGameControls` adds Leave, Pause and a tray of planet actions. Real game controllers also work.
- **Apple TV:** a game controller, with the Siri Remote for menus. `GameControllerEventView` wraps the app in a
  `GCEventViewController`, and `ConnectControllerView` asks for a controller when none is connected during a game.

`GameControllerManager` maps controller sticks and buttons on every platform. Holding the right trigger opens a
quick menu (`RadialMenu`, `RadialMenuView`). The rules behind these controls (`RadialMenu.swift`,
`OnScreenControls.swift`, `LockTargeting.swift`, `Refit.swift`) are kept free of UI so tests can drive them.

## Single-player

Missions, the tutorial and Skirmish come from a `SinglePlayerProvider`, a protocol in `Packages/SinglePlayerAPI`.
The app gets its provider from the one function ParallaxMissions exposes, `makeSinglePlayerProvider()`, in
`Shared/Training/MissionCatalog.swift`. The provider supplies:

- the mission list (`ClientMission`) and whether Skirmish is offered;
- the built-in server: `startGame(_:connection:events:)` returns a `LocalGameSession`;
- optional extras for the studio's build: an About text, colour values, a wordmark, an analytics sink and extra
  licence notices.

A `LocalGameSession` is a game on a server running inside the app. It has the same shape as an online connection:
start, send, pause and disconnect. Its packets come back through the same NetrekProtocol delegate protocol an
online server uses, so `ServerConnectionManager` and `PacketAnalyzer` handle them the same way. Mission news
arrives separately, through `MissionEvents`. In the App Store build that server is NetrekServerLib, run by the
private package.

The open build's provider is `NoSinglePlayerProvider`. It has no missions, no tutorial, no Skirmish and no
built-in server. `SinglePlayerAvailability` then offers Play Online and How to Play, hides the rest, and shows one
line saying missions are not part of the open-source build.

`scripts/bootstrap.sh` copies `scripts/stub-ParallaxMissions` to `../ParallaxMissions` when no package is there.
The stub has the real package's name, product and entry point, so the same project builds with either. Its
`.parallax-missions-stub` file marks it as the stub, and tests check for that file.

## Store, Game Center and analytics

- **Store.** `Shared/Store` is a StoreKit 2 one-time purchase that unlocks the missions the provider marks as
  paid. `Shared/Training/MissionAccess.swift` holds the rules. The price always comes from StoreKit. The open
  build has no paid missions, so it never shows the offer.
- **Game Center.** `GameCenterManager` handles sign-in, achievements and leaderboards. All of them belong to
  single-player, so the app signs in only when the provider has missions or Skirmish and the build has a Game
  Center prefix. The open build never signs in.
- **Analytics.** `Shared/Analytics/Analytics.swift` names the app's events. Their properties are built from the
  app's own fixed values, never from text a player typed or a server sent. The app sends nothing itself: it hands
  events to the provider's `AnalyticsSink`. The open build has no sink, so the events go nowhere and Settings
  shows no switch for them.

## Art and sounds

- **Ship art.** There are two sets, picked in Settings (`Shared/ShipArt/ShipArt.swift`). Parallax's own outlines
  are drawn in code (`Shared/Views/Brand/ShipArtPaths.swift`, `ShipSilhouettes.swift`, `ParallaxShipShapes.swift`)
  from the sources in `design/ships`, under CC BY 4.0 (see `design/ships/README.md`). The Classic set is the MacTrek
  and Gytha pictures in `Shared/ClassicShips.xcassets`, under their own licences in
  `Shared/ClassicShips-LICENSE.md`.
- **Planets.** The planet icons in the apps' asset catalogs came with Darrell Root's client.
- **Sounds.** `Shared/Sounds` holds weapon and explosion sounds from freesound.org (CC BY 3.0) and Parallax's own
  event sounds, written by `design/sounds/make_sounds.py` (CC BY 4.0). `Shared/Sounds/LICENSE.md` lists each file.
  `SoundController` and `GameSounds` play them.
- **Colours and private art.** Views take their colours from the tokens in `Shared/Views/Brand/BrandColors.swift`.
  The open build fills them with neutral values; the studio's package can supply its own. The app icon, launch mark
  and achievement badges come from `../ParallaxMissions/Assets`, where the stub has plain placeholders drawn by
  `scripts/make_placeholder_art.py`.
- **Licences.** `NOTICE.md` lists what each part of the repository is under. The Credits screen shows the same
  notices (`CreditsView.swift`, `OpenSourceNotices.swift`, `ArtLicenceNotices.swift`).
  `scripts/gen_open_source_notices.py` writes `OpenSourceNotices.swift` from the packages' licence files.

## Logging and concurrency

**Logging.** `Shared/Global/GameLogger.swift` wraps `os_log` with categories (network, game state, packets, UI,
performance, commands, input, connection) and levels (debug, info, warning, error, fault). Debug messages are
logged only in debug builds. Use it rather than `print`.

**Concurrency.** The project builds in the Swift 5 language mode. The app's state lives on the main actor:
`ServerConnectionManager`, `GameStateManager` and `GameTimerManager` are marked `@MainActor`, and the Apple TV
target makes the main actor the default (`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`). NetrekProtocol's
`PacketAnalyzer` runs on the main actor too. Network callbacks arrive on other threads, so the callback objects
in `ServerConnectionManager.swift` are `nonisolated` and move to the main actor (`Task { @MainActor in ... }`)
before they touch any state. The renderer draws on the main thread.

## Testing

Run the main suite on the Mac, as in the README:

```bash
xcodebuild test -scheme ParallaxCoreTests -destination 'platform=macOS'
```

`ParallaxCoreTests` imports the Mac app with `@testable import Parallax`, plus NetrekProtocol, NetrekServerLib,
SinglePlayerAPI and ParallaxMissions. Tests never open a socket: `ServerConnectionManager.makeReader` is swapped
for a fake. `ParallaxTestSupport` has a fake single-player provider, a fake store, a recording analytics sink and
mission fixtures.

Some tests need the real missions. They call `skipWithTheStub()` (in `ParallaxTestSupport/ClosedPackage.swift`)
and skip themselves when `../ParallaxMissions` is the stub. A few tests do the opposite and check the open build's
behaviour. The `ParallaxMissionsAppTests` scheme needs the private package and does not build with the stub.

The public repository's CI (`.github/workflows/ci.yml`) clones NetrekServerLib beside the repo, runs
`scripts/bootstrap.sh`, runs the export check and the script tests, builds the Mac app and runs
`ParallaxCoreTests`.

## How this repository is published

This repository is a published copy of a private one. `scripts/export/manifest.txt` lists which files go public,
and `scripts/export/check_export.py` checks that list and scans every exported file for private material before
each release. `scripts/export/publish.py` copies the result here as one commit.
