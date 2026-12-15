# 8 Crosscutting concepts

## 8.1 Domain model

The game state of one match is a `Game` with one `PlayerBoard` per player. All players play on the same
`GameMap`. Players change the state only through commands, each scheduled for a tick.

```mermaid
classDiagram
    direction LR
    class Game {
        tick
        isFinished
        winner
        step()
        schedule(ScheduledCommand)
        checksum()
    }
    class Rules {
        startCredits
        incomeIntervalTicks
        inputDelayTicks
    }
    class GameMap {
        id
        path
        blocked
    }
    class PlayerBoard {
        name
        credits
        income
        lives
        sendMode
    }
    class Tower {
        kind
        level
        cell
        strategy
        activity
    }
    class Creep {
        type
        sender
        health
        speed
    }
    class Projectile {
        targetId
    }
    class ScheduledCommand {
        tick
        player
        sequence
    }
    class Command {
        <<enumeration>>
        buildTower
        upgradeTower
        sellTower
        setStrategy
        sendCreeps
        setSendMode
        surrender
    }

    Game "1" --> "1" Rules
    Game "1" --> "1" GameMap
    Game "1" *-- "2..4" PlayerBoard
    Game "1" o-- "*" ScheduledCommand : pending
    ScheduledCommand --> Command
    PlayerBoard "1" *-- "*" Tower
    PlayerBoard "1" *-- "*" Creep : on this board
    Tower "1" *-- "*" Projectile : rockets
    Creep --> PlayerBoard : sender
```

| Element | Meaning | Code |
|---|---|---|
| `Game` | The deterministic simulation of all boards of one match | `Game.swift` |
| `Rules` | Values that are not tied to a tower or creep type (start values, intervals, delays) | `Rules.swift` |
| `GameMap` | Path points and blocked cells, the same for all boards | `GameMap.swift` |
| `PlayerBoard` | State of one player: credits, income, lives, towers and the creeps walking on this board | `Entities.swift` |
| `Tower`, `Creep`, `Projectile` | Units on a board. Their types and values (`TowerKind`, `CreepType`) come from the original. | `Entities.swift`, `TowerType.swift`, `CreepType.swift` |
| `ScheduledCommand`, `Command` | An action of a player with the tick in which it takes effect | `Command.swift` |

The terms are explained in the glossary (section 12). Section 8.2 gives the reason why all values in
this model are integers.

## 8.2 Determinism

Lockstep (ADR-2) only works if every device computes exactly the same game from the same inputs. The core
is built on these rules:

- The core computes with integers only. Positions are in milli-pixels (1 px = 1000). Distances use the integer square root
  `isqrt`. Angles for the display are computed in the app, never in the core.
- `Game.step()` executes the commands of a tick sorted by player and sequence number,
  then updates towers and creeps board by board, then passes on the creeps that reached the end, then pays
  income. The order is part of the rules.
- Computer opponents use the generator `SplitMix` with a seed from the host. The
  send mode "random" derives the recipient from the game state. The simulation does not use the system's
  random generator.
- `Game.checksum()` hashes the state with FNV-1a (64 bit). The devices compare it every 20
  ticks.
- `NetMessage.simulationVersion` changes with every change to rules or simulation. Saved
  games of another simulation version are dropped. Online rounds only bring together devices with the same
  protocol version.

```mermaid
flowchart LR
    setup[MatchSetup<br/>map, rules, names, seed] --> sim1[Game on device A]
    setup --> sim2[Game on device B]
    cmds[Commands with tick] --> sim1
    cmds --> sim2
    sim1 --> h1[checksum A]
    sim2 --> h2[checksum B]
    h1 --> cmp{equal?}
    h2 --> cmp
    cmp -- yes --> go[go on]
    cmp -- no --> stop[desynced: game stops on all devices]
```

## 8.3 Checking external input (Postel's law)

After a crash caused by an unexpected value from Game Center, one rule applies everywhere: every value
from outside is checked before use. "Outside" means other devices, Bonjour TXT records, Game Center,
saved files and received map files.

| Source | Check |
|---|---|
| Messages from other devices | JSON decoding with `try?`. An unknown message is ignored. TCP messages larger than 1 MB drop the connection. |
| Commands from other devices | `Game.schedule` ignores commands for unknown players and for past ticks. `Game.execute` checks credits, cell and tower state and rejects the command the same way on every device. |
| Setup from the host | `Rules.isPlausible` checks each value against a range. Names are cut to 24 characters without line breaks (`MatchSetup.cleanName`). |
| Host handover | Packets and surrender ticks are only accepted for players of this game. |
| Round trip measurement | Pings outside a plausible clock range are not answered. Round trips outside 0 to 30 s are dropped. |
| Game Center values | Percentages and scores are limited to their range. |
| Map files | At most 64 KB are read. A map must pass every rule of `CustomMap` (path on the edge, 20 to 120 cells, at most 4 jumps …). A broken file in the store is skipped and logged. |
| Map of a round | `MatchMap.resolve` checks the map text like a received file. The text must also give the announced `u:` ID. Otherwise the guest leaves the round (`invalidMap`, `mapMismatch`). |
| Saved game | Simulation version and plausible rules are checked. The replay must end with all inputs used. |

The robustness tests (`RobustnessTests.swift`) feed broken values into these checks.

## 8.4 Pause, leaving and lost connections

A network game has no referee. The host settles everything that must be settled once.

| Event | Rule |
|---|---|
| A player pauses (also by going to the background) | The game pauses on all devices. Only the player who paused can resume. A countdown of 3 seconds follows, 1 second after a pause shorter than 5 seconds. |
| Pause longer than 2 minutes | The host sends `pauseExpired`. The player who paused is out. |
| Two players pause at the same moment | The pause that reached the host first counts. |
| A guest leaves | The guest surrenders in the host's next bundle. The others go on. |
| The host leaves | Host handover (section 6.5). |
| Connection to the last opponent lost | Game Center: the device that was online wins (section 6.4). Nearby: no winner. |


Pause and host handover are state machines in the core. Their transitions are pure functions of the
current state and the time (`NetworkMatch.Pause` in `NetworkMatch+Pause.swift`, `Migration` in
`NetworkMatch+Handover.swift`). `NetworkMatch` only checks who may trigger a transition, for example that only the host settles whose pause counts. `MatchStateTests` checks every transition without a network.

```mermaid
stateDiagram-v2
    [*] --> running
    running --> paused : paused
    paused --> countdown : resumed (1 s after a pause under 5 s, otherwise 3 s)
    paused --> countdown : expired after 2 min, the player who paused is out
    countdown --> paused : paused again by the same player, time paused counts on
    countdown --> running : countdown over
```

In a handover the first candidate becomes the new host, every other device is its guest. A guest that
cannot reach the candidate within 6 s, or gets no answer within 15 s, drops it and tries the next one.
The new host waits at most 12 s for the others. With no candidate left the handover has failed.

## 8.5 Energy efficiency

Energy is measured on a real iPhone with the Instruments Power Profiler and Time Profiler
(`tools/energy/`). All results are in [`docs/energy.md`](../../energy.md). The concept has four parts:

1. Measure before changing. The largest saving in round 1 came from a place nobody expected: the
   labels of 22 buttons were localized again 20 times a second. Only the Time Profiler showed it.
2. Judge an optimization by the whole device. 20 % less CPU for the app was only about 4 % less power for the whole
   iPhone in a game, because the display, the radio and the system's base load use most of it.
3. Lower the frame rate where nothing moves fast. The start screen animation runs at 30 instead of 60 frames per
   second. The game clock drops to an idle rate during a pause. In Low Power Mode the boards draw at 30
   frames per second.
4. Game feel comes before energy. Sending a bundle only every 2 or 4 ticks saved up to 61 % of the Wi-Fi
   bytes. But with a bundle every 4 ticks the game stalled for a moment in more than half of all seconds.
   With every 2 ticks it still stalled now and then. The app sends a bundle every tick (ADR-6).

The evaluation after a game takes up the topic. It rates each player's defense with defense rate,
utilization and defense share.

## 8.6 Localization

- English is the source language. German is the translation in the String Catalog
  `Localizable.xcstrings`.
- The player can switch the language with a flag on the start screen. Without a choice the device language
  applies. `L("…")` in `AppLanguage.swift` looks up a text in the chosen language.
- `tools/strings/normalize.swift` writes the catalog in Xcode's own layout, so that Xcode does not rewrite
  the whole file after a change by a script.

## 8.7 Versions and compatibility

| Number | Meaning | Example |
|---|---|---|
| Major | 1 since the App Store release | 1 |
| Minor M | `NetMessage.protocolVersion` − 7. Changes with every change that breaks network play. Devices with the same minor version always play together. | Protocol 9 = 1.2 |
| Patch P | Counts the commits within a minor version, starting at 0 | 1.2.3 |
| Build B | Counts all commits | 72 |

`./build.sh commit` sets all four numbers and tags the first commit of a minor version. Game Center
(`playerGroup`) and Bonjour (`CS<protocol>-…`) only bring together devices with the same protocol
version. A device that finds another version tells the player whether the other device has a newer or an
older version. It does not ask for an update, because the newer version may not be in the App Store yet.

Since protocol version 9 (version 1.2) online games play with the same computer opponents as games on one
device (simulation version 10).

## 8.8 Feature switches

`Features.swift` holds switches for functions that are not finished. Their entry points only appear where
a switch is on.

| Switch | Value |
|---|---|
| `customMaps` | On in all builds since version 1.2 |
| `customMapCloudSync` | Off until the iCloud capability is set up |
| `CSGameCenter` (Info.plist) | Switches sign-in, leaderboards, achievements and online games on |

## 8.9 Testing

| Level | Tool | Content |
|---|---|---|
| Unit and component tests of the core | `swift test -c release` in `CreepSmashCore` (214 tests, 6 of them for `CreepSmashMapArt`) | Rules against values of the original map "Blue", towers, creeps, bots, lobby, lockstep with simulated transports, pause and handover states, handover, map rules, editor, saved games, robustness |
| Reference games | `ReferenceGameTests` with `ReferenceGames.json` | Whole games with fixed inputs. Their course and checksums must not change within a simulation version. |
| Message format | `MessageFormatTests` with `MessageFormat.json` | The recorded wire format of every network message. A change shows up as a failing test and needs a new protocol version. |
| App tests | `./build.sh uitest`: `CreepSmashTests`, `CreepSmashUITests` | 7 screen snapshots on three device sizes (iPhone 667 × 375 and 956 × 440 points, iPad 1376 × 1032 points), unit tests of `GameHUD`, launch scenarios, rematch, the Game Center rules and the scorekeeping with test services (`TestServices`), 3 XCUITest flows |
| Online scenarios | `./build.sh scenario` | Simulators play rematch, pause, pause limit, lost connection and a guest leaving. Screenshots and network log per device. |
| Network games on one Mac | `./build.sh duo`, `play`, `quad`, `quad hostquit` | Two to four simulators play each other over Bonjour with the autopilot. Screenshots at the end. |
| Online games | TestFlight builds with `NETLOG=1` on real devices | Game Center works only on real devices. The network log shows waiting time, round trip, input delay and traffic per second. |
| Energy | `tools/energy/measure.sh`, `online.sh` | The same scenes every time on the same iPhone |

The lockstep tests connect several `NetworkMatch` instances through in-memory transports and check that
all of them reach the same checksum, also after a host handover.

## 8.10 Diagnostics

Without a server there is no central log. Test builds compiled with `NETLOG` write one line per event and
one line per second of play to `Documents/netlog.txt`: tick, time spent waiting, how far the packets of
the others are ahead, host, round trip, input delay, messages and bytes sent. Testers send the file from
the options. App Store builds write nothing.

## 8.11 Privacy

The app collects no data and does not track. It needs no account of its own, because Game Center signs the
player in. The privacy manifest `PrivacyInfo.xcprivacy` declares only the use of `UserDefaults`. The only
request to a server other than Game Center is the online check in section 6.4. It sends no data.

## 8.12 Generated assets

Graphics, sounds, music and maps are generated by scripts, not drawn by hand:

| Asset | Script |
|---|---|
| 14 maps (pictures and `BuiltInMaps.swift`) | `tools/maps/generate.py`, `tools/maps/embed.py` |
| Tower and creep sprites | `tools/sprites/sprites.py` |
| Sound effects | `tools/sounds/sfx.py` |
| Music | `tools/music/compose.py` |
| Logo and app icon | `tools/logo/logo.py`, `tools/logo/icon.py` |

This keeps every asset under the MIT License and makes a change reproducible.

## 8.13 Services and dependencies

Game Center, the records, sounds, music, the route to the map workshop and the inbox for received maps
exist once per app. `AppServices.live` in `Services.swift` creates them. The shared instances (`.shared`)
appear only there.

| Consumer | How it gets the services |
|---|---|
| Views | From the SwiftUI environment, which `CreepSmashApp` fills with `.services(.live)` |
| `GameController`, `Scorekeeper`, `OnlineRound`, `Matchmaker` | Through their initializers, as small protocols: `RecordKeeping`, `GameCenterRounds`, `GameSounds` |
| Tests | `TestServices`: a record in memory, no Game Center, no sound. It keeps what the game reports, so a test can check it. |
| Previews | Sound effects and music are optional in the environment. Without them a preview stays silent. |

Each protocol contains only what its consumers need. `GameCenterRounds`, for example, offers reporting a
game, ending an online round and looking for players, but not the sign-in.

## 8.14 Layers, principles and patterns

The code follows the dependency rule of Clean Architecture: dependencies point inward only.

| Layer | Contents | May use |
|---|---|---|
| Domain | `CreepSmashCore`: `Game`, rules, bots, lockstep, maps | Foundation, CryptoKit |
| Application | `Match`, `LocalMatch`, `NetworkMatch`, lobby | Domain |
| Adapters | `CreepSmashMapArt`, views, `GameController`, GameKit, Bonjour, stores | everything inside |
| Composition | `AppServices.live` | everything |

Simplification: domain and application share one package. Ports of the core, implemented by the app:
`Transport`, `CloudKeyValueStore`. Ports inside the app: `RecordKeeping`, `GameCenterRounds`, `GameSounds`.

| Principle or pattern | Where |
|---|---|
| Single responsibility | One reason to change per file: `NetMessages`, `Lobby`, `NetworkMatch+Pause` …, `GameHUD`, `Scorekeeper` (11.3) |
| Interface segregation | Small service protocols instead of whole classes (8.13) |
| Dependency inversion | Core defines `Transport`, app implements it (ADR-4, ADR-5) |
| Composition root, dependency injection | `AppServices.live`, initializers, SwiftUI environment (ADR-11) |
| Command | `Command` with execution tick: lockstep, saved games, replays (ADR-2, ADR-9) |
| State machine | Pause, host handover (8.4), `Matchmaker` |
| Strategy | `TargetStrategy` of towers, playing styles of bots |
| Events | `Game.step()` collects `GameEvent`s in `game.events` for sound and effects. The core knows no UI. |
| Observer | `@Observable` models (`GameController`, `OnlineRound`, `GameCenter` …), views redraw on change |
| Value types, pure functions | `GameHUD`, `LaunchScenario`, `Pause.Phase` transitions: testable without a device |
| Golden master | `ReferenceGames.json`, `MessageFormat.json` (8.9) |

CUPID properties:

| Property | Where |
|---|---|
| Composable | Core usable without the app (tests, extensions) |
| Unix philosophy | Small types with one task, for example `RoundTripMeter`, `ConnectionCheck` |
| Predictable | Deterministic simulation, checksums, reference games |
| Idiomatic | Swift value types, SwiftUI, Observation, Swift package |
| Domain-based | Names from the game: `Creep`, `Tower`, `PlayerBoard`, `sendMode` |
