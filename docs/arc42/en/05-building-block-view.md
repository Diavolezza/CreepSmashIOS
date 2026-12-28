# 5 Building block view

## 5.1 Whitebox overall system (level 1)

Rationale: split as in ADR-4. What must compute the same on every device lies in `CreepSmashCore`. The app
connects it to screen, network and storage. External partners as in section 3. App Store and support
pages have no runtime interface and are left out.

```mermaid
flowchart TB
    player([Player])
    others([Other devices<br/>in the round])
    gc[Game Center]
    ck[CloudKit]
    files[Files, AirDrop,<br/>Messages, Mail]
    apple[www.apple.com]
    dev([Developer])

    subgraph app["CreepSmash app (target CreepSmash, folder CreepSmash/)"]
        ui[User interface<br/>SwiftUI views]
        ctrl[Game control<br/>GameController]
        mm[Matchmaking<br/>Matchmaker, NearbyFinder, GameCenter]
        svc[Device services<br/>stores, sound, language,<br/>ConnectionCheck, NetLog,<br/>OnlinePresence]
    end
    core[["CreepSmashCore<br/>(Swift package, no UI)"]]
    art[["CreepSmashMapArt<br/>(same package)"]]
    ext["App extensions<br/>MapPreview, MapThumbnail"]
    tools["tools/<br/>(Python and shell, on the Mac only)"]

    player <--> ui
    ui --> ctrl
    ui --> mm
    ui --> svc
    ctrl --> core
    mm --> core
    svc --> core
    ext --> art
    svc --> art
    ui --> art
    art --> core
    mm <-- "GameKit" --> gc
    mm <-- "TCP over Bonjour" --> others
    gc <--> others
    svc <-- ".creepmap files" --> files
    files --> ext
    svc <-- "online count" --> ck
    svc -- "test page after<br/>a lost connection" --> apple
    svc -- "network log<br/>(test builds)" --> dev
    tools -. "generates maps, sprites,<br/>sounds, music, icon" .-> app
    tools -. "generates BuiltInMaps.swift" .-> core
```

Imports: the core uses only Foundation and CryptoKit (IDs of own maps). Map pictures need Core Graphics
and ImageIO, so they live in the second library, `CreepSmashMapArt`. Neither library imports SwiftUI,
GameKit or the Network framework.

| Building block | Responsibility | Interfaces | Location |
|---|---|---|---|
| CreepSmashCore | Rules and values, deterministic simulation, computer opponents, lockstep, lobby, host handover, maps and editor logic, saved games, statistics, achievements. 27 files, about 6,500 lines, 220 tests. | Provides `Match`, `Game`, `CustomMap`. Expects `Transport`, `CloudKeyValueStore`. | `CreepSmashCore/Sources/CreepSmashCore/`, tests in `CreepSmashCore/Tests/`. App tests: `CreepSmashTests/`, `CreepSmashUITests/`. |
| CreepSmashMapArt | Draws map pictures (Core Graphics) for workshop, boards of own maps and Quick Look. The app caches them. | Provides `MapRenderer`. Uses `CustomMap`. | `CreepSmashCore/Sources/CreepSmashMapArt/`, 6 tests |
| User interface | Start screen, setup, multiplayer, game screen, results, records, map workshop and editor, options, credits | Touch, keyboard, pointer | All other files in `CreepSmash/`, e.g. `*View.swift`, `GameScreen.swift`, `GameLayouts.swift`, `*Overlay*.swift`, `ControlPanel.swift` |
| Game control | Runs a game on the display clock, turns taps into commands, events into effects and sound, prepares the HUD, saves games | Uses `Match` | `CreepSmash/GameController.swift`, `GameHUD.swift`, `OnlineRound.swift`, `ConnectionMonitor.swift`, `Scorekeeper.swift`, `GameResult.swift`, `Effects.swift` |
| Matchmaking | Finds players nearby (Bonjour) or via Game Center, runs the lobby until the start | GameKit, Network framework. Provides `Transport` implementations. | `CreepSmash/Matchmaker.swift`, `Nearby.swift`, `GameCenter*.swift`, `GameCenterSession.swift` |
| Device services | Records (`ProgressStore`), saved game (`SavedGameStore`), own maps and sharing (`CustomMapLibrary`, `MapSharing`), sound and music (`SoundManager`), language (`AppLanguage`), online check (`ConnectionCheck`), online count (`OnlinePresence`), network log (`NetLog`), feature switches (`Features`), composition root (`AppServices`) | `UserDefaults`, files, share sheet, `NWPathMonitor`, HTTPS, CloudKit | `CreepSmash/*Store.swift`, `CustomMapLibrary.swift`, `MapSharing.swift`, `SoundManager.swift`, `AppLanguage.swift`, `ConnectionCheck.swift`, `OnlinePresence.swift`, `NetLog.swift`, `Features.swift`, `Services.swift` |
| App extensions | `MapPreview`: `.creepmap` in Quick Look. `MapThumbnail`: its icon in Files. | Quick Look extension points. Use `MapRenderer`, `CustomMap`. | `MapPreview/`, `MapThumbnail/` |
| tools/ | Generates maps, sprites, sound effects, music, logo, app icon. Energy measurement, App Store and Game Center setup. | Writes `Assets.xcassets`, `Sounds/`, `BuiltInMaps.swift`. App Store Connect API. | `tools/`, `build.sh` |

Test hooks: `LaunchScenario.swift`, `LaunchSamples.swift` (start arguments for tests and screenshots),
`EnergyCounters.swift` (only with `ENERGY`). Open issues: section 11.

### Important interfaces

| Interface | Defined in | Purpose |
|---|---|---|
| `Match` | `CreepSmashCore/Match.swift` | A running game. `issue(_:)`: command of the local player. `advance()`: one tick, or `false` while waiting for others. `GameController` does not know whether opponents are computers or people. |
| `Transport` | `CreepSmashCore/NetMessages.swift` | Connection to another device: complete, in order, no loss. Implemented by `StreamTransport` (TCP, nearby) and `MeshLink` links (Game Center). |
| `CloudKeyValueStore` | `CreepSmashCore/CustomMapStore.swift` | iCloud key-value store behind a protocol, so the map store is testable without iCloud. |

## 5.2 Level 2: CreepSmashCore

Rationale: split by reason for change. Rules and simulation change with game design and simulation
version, the network part with the protocol version, maps with the map format. `Match` hides whether
opponents are local bots or other devices.

```mermaid
flowchart TB
    subgraph match["Match"]
        lm[LocalMatch]
        nm[NetworkMatch]
    end
    subgraph net["Network"]
        lobby[HostLobby / GuestLobby]
        msg[NetMessage, NetBundle]
        tp{{Transport}}
        mesh[MeshLink, MeshHandover]
    end
    game[Game<br/>simulation of all boards]
    rules[Rules, TowerKind, CreepType,<br/>Command, Entities]
    bot[Bot<br/>computer opponent]
    subgraph maps["Maps"]
        gm[GameMap, BuiltInMaps]
        cm[CustomMap, MapFile, MapEditor,<br/>MapTempo, CustomMapStore]
    end
    saved[SavedGame]
    prog[Progress<br/>stats, records, achievements]

    lm --> game
    lm --> bot
    lm --> saved
    nm --> game
    nm --> bot
    nm --> msg
    nm --> tp
    lobby --> msg
    lobby --> tp
    mesh -. implements .-> tp
    game --> rules
    game --> gm
    bot --> game
    cm --> gm
    prog --> game
```

| Building block | Files | Responsibility |
|---|---|---|
| Game | `Game.swift`, `Entities.swift`, `IntMath.swift` | State of all boards. `step()` computes one tick: due commands, towers, creeps, arrived creeps passed on, income, end check. The order inside `step()` is part of the rules. |
| Rules and types | `Rules.swift`, `TowerType.swift`, `CreepType.swift`, `Command.swift` | Values from the original (16 creeps, 6 towers with up to 4 levels), commands, events, reasons for rejection |
| Bot | `Bot.swift` | Computer opponent: three levels, playing style drawn per game. Same seed, so the same commands on every device. |
| LocalMatch | `Match.swift` | Game on one device: queries the bots, schedules their commands, records the player's inputs for `SavedGame` |
| NetworkMatch | `NetworkMatch.swift`, `+Pause`, `+Players`, `+Rematch`, `+Handover`, `RoundTripMeter.swift` | Lockstep with other devices: sends bundles, waits for all people in the game, measures round trip, compares checksums, pause, surrender, handover |
| HostLobby, GuestLobby | `Lobby.swift` | Seats before the start. Host seats guests in order of arrival, gives free seats to computers, sends `welcome` with the `MatchSetup`. |
| NetMessage | `NetMessages.swift` | All messages as JSON. Defines `protocolVersion`, `simulationVersion`, `MatchMap`. |
| MeshLink, MeshHandover | `MeshLink.swift` | Turns a Game Center match (all to all) into point-to-point `Transport`s. Elects who opens the round, connects for a handover. |
| Maps | `GameMap.swift`, `BuiltInMaps.swift`, `CustomMap.swift`, `MapFile.swift`, `MapEditor.swift`, `MapTempo.swift`, `CustomMapStore.swift` | Path and blocked cells, 14 built-in maps, format and rules of own maps, editor logic, storage. Pictures: `CreepSmashMapArt`. |
| SavedGame | `SavedGame.swift` | Setup and inputs of a game against the computer, replayed to continue |
| Progress | `Progress.swift` | Statistics per game, defense evaluation, fastest wins, achievements |

## 5.3 Level 2: CreepSmash app

Rationale: views show state and pass on input. They store only small display settings (last tab shown).
`CreepSmashApp` creates the `Match`, `GameController` runs it. Matchmaking is separate, because it ends at
the start. GameKit, network, game data and sound each have their own type. `AppServices.live`
(`Services.swift`) is the composition root: `.shared` appears only there (exceptions in section 8.13). Views read services from the
SwiftUI environment. `GameController`, `Scorekeeper`, `OnlineRound` and `Matchmaker` get them as small
protocols (`RecordKeeping`, `GameCenterRounds`, `GameSounds`) through their initializers, so tests can
pass their own.

```mermaid
flowchart TB
    root[CreepSmashApp, RootView]
    menu[MenuView, SetupView,<br/>MapCard, RulesView]
    mp[MultiplayerView, MatchmakingStatus,<br/>OnlineView]
    gs[GameScreen, GameLayouts, overlays,<br/>BoardView, ControlPanel, GroupViews]
    rep[GameReportView, GameReportCharts,<br/>HallOfFameView]
    ws[MapWorkshopView, MapEditorView,<br/>MapEditorSidePanel, MapEditorTools]
    svcs[AppServices]

    gctl[GameController, GameHUD]
    round[OnlineRound, ConnectionMonitor]
    score[Scorekeeper]
    fx[EffectStore]
    mmk[Matchmaker]
    near[NearbyFinder, StreamTransport]
    gcs[GameCenter, GameCenterSession]
    cc[ConnectionCheck]
    pres[OnlinePresence]
    stores[ProgressStore, SavedGameStore,<br/>CustomMapLibrary]
    sound[SoundManager]

    root --> svcs
    svcs -. "environment" .-> gcs
    svcs -. "environment" .-> stores
    svcs -. "environment" .-> sound
    root --> menu
    root --> mp
    root --> gs
    root --> rep
    root --> ws
    root --> pres
    mp --> mmk
    mp --> pres
    mmk --> pres
    mmk --> near
    mmk --> gcs
    gs --> gctl
    gctl --> fx
    gctl --> sound
    gctl --> round
    gctl --> score
    score --> stores
    round --> cc
    rep --> stores
    ws --> stores
```

| Building block | Responsibility |
|---|---|
| `AppServices` | Creates the services once (Game Center, records, sounds, music, workshop route, map inbox), hands them to views and models (section 8.13) |
| `GameController`, `GameHUD` | Owns the `Match`. Per display refresh: all due ticks (at most 5 per frame), positions for interpolation, events to effects and sound, saving every 30 s of play. After the end the boards stop drawing once the last effects are over (online only when nobody plays any more). `GameHUD`: values of header and control panel, each observed on its own and set only when it changes. |
| `OnlineRound`, `ConnectionMonitor` | Online side of a game: status and events of the `NetworkMatch`, shared pause, handover, rematch, texts for connection problems. `ConnectionMonitor`: whom the game waits for, slow connection. |
| `Scorekeeper` | Statistics during the game, saved game for "Continue later". At the end: records, achievements, leaderboard entries. |
| `EffectStore` | Short display effects (lasers, explosions, floating numbers, tower aim). Not game state. |
| `Matchmaker` | One state machine for all ways into a round: quick game, code, joining, invitation, random opponents, party code. Creates lobby and `NetworkMatch`. |
| `NearbyFinder`, `StreamTransport` | Bonjour advertising and browsing, TCP with length-prefixed messages |
| `GameCenter`, `GameCenterSession` | Sign-in, leaderboards, achievements, match requests, party codes. `GameCenterSession` waits up to 30 s for all players of a `GKMatch`, then hands it over as `MeshLink`. |
| `ConnectionCheck` | Watches network path and background time. After a lost connection: was this device online? (section 6.4) |
| `OnlinePresence` | Keeps an entry in CloudKit while the app is in the foreground. Counts for the multiplayer page how many others are online and how many of them search for random opponents. |
| Stores | Records in `UserDefaults`, saved game and own maps in Application Support, map pictures in Caches |

## 5.4 Interaction across the levels

This picture shows several levels at once on purpose: neighboring systems, the app, the game core and single
classes. The single levels are in 5.1 to 5.3. Here you can see how the building blocks work together, for example
from a tap in the user interface to the computation in `Game`.

[![Interaction of the building blocks of CreepSmash: app, game core CreepSmashCore and Apple's services](../images/architecture.en.svg)](https://diavolezza.github.io/creepsmash/architecture.html)

The green arrows show the course of a game. In the picture the lobby belongs to the `Matchmaker`, its code is in
`CreepSmashCore`. Sound, music, the online check and `tools/` are not in the picture.

On the [interactive page](https://diavolezza.github.io/creepsmash/architecture.html) you can click the building blocks. It has
explanations and links to the code.
