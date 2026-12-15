# 5 Building block view

## 5.1 Whitebox overall system (level 1)

Rationale: the split follows ADR-4. Everything that must compute the same on every device lies in
`CreepSmashCore`. The app connects the core to the screen, the network and the storage of the device. The
external partners are those of the business and technical context (section 3). The App Store and the
support pages have no interface at runtime and are left out.

```mermaid
flowchart TB
    player([Player])
    others([Other devices<br/>in the round])
    gc[Game Center]
    files[Files, AirDrop,<br/>Messages, Mail]
    apple[www.apple.com]
    dev([Developer])

    subgraph app["CreepSmash app (target CreepSmash, folder CreepSmash/)"]
        ui[User interface<br/>SwiftUI views]
        ctrl[Game control<br/>GameController]
        mm[Matchmaking<br/>Matchmaker, NearbyFinder, GameCenter]
        svc[Device services<br/>stores, sound, language,<br/>ConnectionCheck, NetLog]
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
    svc -- "test page after<br/>a lost connection" --> apple
    svc -- "network log<br/>(test builds)" --> dev
    tools -. "generates maps, sprites,<br/>sounds, music, icon" .-> app
    tools -. "generates BuiltInMaps.swift" .-> core
```

The core imports only Foundation and, for the IDs of own maps, CryptoKit. Map pictures need Core
Graphics and ImageIO. They are drawn in the second library of the package, `CreepSmashMapArt`. Neither
library imports SwiftUI, GameKit or the Network framework.

| Building block | Responsibility | Interfaces | Location |
|---|---|---|---|
| CreepSmashCore | Game rules and values, deterministic simulation of all boards, computer opponents, lockstep protocol, lobby, host handover, maps and map editor, saved games, statistics and achievements. 27 source files, about 6,500 lines, 207 tests. | Provides `Match`, `Game`, `CustomMap`. Expects `Transport` and `CloudKeyValueStore`. | `CreepSmashCore/Sources/CreepSmashCore/`, tests in `CreepSmashCore/Tests/`. App tests in `CreepSmashTests/` and `CreepSmashUITests/`. |
| CreepSmashMapArt | Draws pictures of maps with Core Graphics for the workshop, the boards of own maps and the Quick Look extensions. The app caches the pictures. | Provides `MapRenderer`. Uses `CustomMap` from the core. | `CreepSmashCore/Sources/CreepSmashMapArt/`, 6 tests |
| User interface | Start screen, setup, multiplayer page, game screen with boards and controls, results and evaluation, records, map workshop and editor, options, credits. | Touch, keyboard and pointer input from the player | `CreepSmash/*View.swift`, `GameScreen.swift`, `GameLayouts.swift`, `*Overlay*.swift`, `BoardView.swift`, `ControlPanel.swift` |
| Game control | Runs a game on the display clock, turns taps into commands, collects events for effects and sound, prepares the values shown (HUD), saves games. | Uses `Match` | `CreepSmash/GameController.swift`, `GameHUD.swift`, `OnlineRound.swift`, `ConnectionMonitor.swift`, `Scorekeeper.swift`, `Effects.swift` |
| Matchmaking | Finds other players nearby (Bonjour) or through Game Center and runs the lobby until the game starts. | GameKit, Network framework. Provides `Transport` implementations. | `CreepSmash/Matchmaker.swift`, `Nearby.swift`, `GameCenter*.swift`, `GameCenterSession.swift` |
| Device services | Persistent records (`ProgressStore`), saved game (`SavedGameStore`), own maps and their exchange (`CustomMapLibrary`, `MapSharing`), sound and music (`SoundManager`), language (`AppLanguage`), check after a lost connection (`ConnectionCheck`), network log for test builds (`NetLog`), feature switches (`Features`). | `UserDefaults`, files, share sheet, `NWPathMonitor`, HTTPS | `CreepSmash/*Store.swift`, `CustomMapLibrary.swift`, `MapSharing.swift`, `SoundManager.swift`, `AppLanguage.swift`, `ConnectionCheck.swift`, `NetLog.swift`, `Features.swift`, `Services.swift` |
| App extensions | `MapPreview` shows a `.creepmap` file in Quick Look. `MapThumbnail` draws its icon in the Files app. | Quick Look extension points of iOS. Use `MapRenderer` and `CustomMap`. | `MapPreview/`, `MapThumbnail/` |
| tools/ | Generates the 14 maps, the sprites of towers and creeps, the sound effects, the music, the logo and the app icon. Contains the energy measurement scripts and the App Store and Game Center setup. | Writes into `CreepSmash/Assets.xcassets`, `CreepSmash/Sounds/` and `BuiltInMaps.swift`. App Store Connect API. | `tools/`, `build.sh` |

Open issues of the building blocks are listed in section 11.

### Important interfaces

| Interface | Defined in | Purpose |
|---|---|---|
| `Match` | `CreepSmashCore/Match.swift` | A running game: `issue(_:)` for a command of the local player, `advance()` computes one tick or returns `false` while waiting for other players. `GameController` does not depend on whether the opponents are computers or people. |
| `Transport` | `CreepSmashCore/NetMessages.swift` | A connection to another device that delivers messages completely, in order and without loss. Implemented by `StreamTransport` (TCP, nearby) and by `MeshLink` links (Game Center). |
| `CloudKeyValueStore` | `CreepSmashCore/CustomMapStore.swift` | Abstraction of the iCloud key-value store, so the map store can be tested without iCloud. |

## 5.2 Level 2: CreepSmashCore

Rationale: the core is split by reason for change. Rules and simulation change with the game design and
the simulation version. The network part changes with the protocol version. Maps change with the map
format. `Match` hides from the app whether the opponents are local bots or other devices.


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
| Game | `Game.swift`, `Entities.swift`, `IntMath.swift` | Holds the state of all boards and computes one tick in `step()`: execute the commands due, move towers and creeps, pass arrived creeps on, pay income, check the end. The order inside `step()` is part of the rules. |
| Rules and types | `Rules.swift`, `TowerType.swift`, `CreepType.swift`, `Command.swift` | Values from the original (16 creeps, 6 towers with up to 4 levels), commands of the players, events and reasons for rejection. |
| Bot | `Bot.swift` | Computer opponent with three levels and playing styles drawn per game. Computes the same commands on every device, because every device uses the same seed. |
| LocalMatch | `Match.swift` | Game on one device: asks the bots for commands, schedules them, records the player's inputs for `SavedGame`. |
| NetworkMatch | `NetworkMatch.swift`, `NetworkMatch+Pause.swift`, `NetworkMatch+Players.swift`, `NetworkMatch+Rematch.swift`, `NetworkMatch+Handover.swift`, `RoundTripMeter.swift` | Lockstep game with other devices: sends bundles, waits for the bundles of all people still in the game, measures the round trip, compares checksums, handles pause, surrender and host handover. |
| HostLobby, GuestLobby | `Lobby.swift` | Seats before the start. The host fills seats in the order guests arrive, gives free seats to computers and sends `welcome` with the `MatchSetup` to all. |
| NetMessage | `NetMessages.swift` | All messages between devices, as JSON. `protocolVersion` and `simulationVersion` are defined here. |
| MeshLink, MeshHandover | `MeshLink.swift` | Turns a Game Center match, in which every device reaches every other, into point-to-point `Transport`s. Elects which device opens the round and builds the connections for a host handover. |
| Maps | `GameMap.swift`, `BuiltInMaps.swift`, `CustomMap.swift`, `MapFile.swift`, `MapEditor.swift`, `MapTempo.swift`, `CustomMapStore.swift` | Path and blocked cells, the 14 built-in maps, the format and rules of own maps, the editor logic, storing own maps. Map pictures are drawn in `CreepSmashMapArt`. |
| SavedGame | `SavedGame.swift` | Setup and inputs of a game against the computer. Continuing replays them. |
| Progress | `Progress.swift` | Statistics per game, defense evaluation, leaderboard of fastest wins, achievements. |

## 5.3 Level 2: CreepSmash app

Rationale: views display state and pass on input. They store only small display settings themselves,
such as the last tab shown. `CreepSmashApp` creates the `Match`, `GameController` runs it. Matchmaking is
separate from the game screen, because it ends when the game starts. GameKit, network, game data and sound
each have their own type, so the views stay free of them. `AppServices.live` in `Services.swift` is the
composition root: the shared instances (`.shared`) appear only there. Views read the services
from the SwiftUI environment. `GameController`, `Scorekeeper`, `OnlineRound` and `Matchmaker` get them
through their initializers as small protocols (`RecordKeeping`, `GameCenterRounds`, `GameSounds`), so
tests can hand in their own.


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
    mp --> mmk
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
| `AppServices` | Creates the services once (Game Center, records, sounds, music, workshop route, map inbox) and hands them to the views and models. Section 8.13. |
| `GameController`, `GameHUD` | Owns the `Match`. On each display refresh it computes as many ticks as are due (at most 5 per frame), remembers positions for interpolation, passes events to effects and sound, saves every 30 s of play. `GameHUD` holds the values of the header and control panel and changes at most once per tick. |
| `OnlineRound`, `ConnectionMonitor` | The online side of a game: status and events of the `NetworkMatch`, shared pause, host handover, rematch and the texts for connection problems. `ConnectionMonitor` reports whom the game waits for and whether the connection is slow. |
| `Scorekeeper` | Statistics while a game runs and the saved game for "Continue later". At the end of a game it stores records, achievements and leaderboard entries. |
| `EffectStore` | Short-lived display effects (laser beams, explosions, floating numbers, tower aim). Not part of the game state. |
| `Matchmaker` | One state machine for all ways into a round: quick game, round with a code, joining, Game Center invitation, random opponents, party code. Creates the lobby and finally the `NetworkMatch`. |
| `NearbyFinder`, `StreamTransport` | Bonjour advertising and browsing, TCP connections with length-prefixed messages. |
| `GameCenter`, `GameCenterSession` | Sign-in, leaderboards, achievements, match requests and party codes. `GameCenterSession` waits until all players of a `GKMatch` are connected (at most 30 s) and hands the match over as a `MeshLink`. |
| `ConnectionCheck` | Watches the network path and time in the background. After a lost connection it checks whether this device was online (see section 6.4). |
| Stores | Records in `UserDefaults`, the saved game and own maps as files in Application Support, map pictures in Caches. |
