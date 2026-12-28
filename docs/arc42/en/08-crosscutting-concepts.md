# 8 Crosscutting concepts

## 8.1 Domain model

A match is a `Game` with one `PlayerBoard` per player on a shared `GameMap`. Players change the state
only through commands, each scheduled for a tick.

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

Terms: glossary (section 12). Why all values are integers: section 8.2.

## 8.2 Determinism

Lockstep (ADR-2) needs every device to compute the same game from the same inputs. Rules of the core:

- Integers only. Positions in milli-pixels (1 px = 1000), distances with the integer square root `isqrt`.
  Display angles are computed in the app, never in the core.
- `Game.step()` runs a fixed order: commands of the tick (by player and sequence number), towers and
  creeps board by board, creeps that reached the end, income. The order is part of the rules.
- Randomness: computer opponents use `SplitMix` with a seed from the host. Send mode "random" derives
  the recipient from the game state. Never the system's random generator.
- `Game.checksum()` (FNV-1a, 64 bit) is compared every 20 ticks.
- `NetMessage.simulationVersion` changes with every change to rules or simulation. Saved games of another
  simulation version are dropped. Only devices with the same protocol version meet.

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

Since a crash caused by an unexpected Game Center value, every value from outside is checked before use:
other devices, Bonjour TXT records, Game Center, saved files, received map files.

| Source | Check |
|---|---|
| Messages from other devices | JSON decoding with `try?`. An unknown message is ignored. TCP messages larger than 1 MB drop the connection. |
| Commands from other devices | `Game.schedule` ignores commands for unknown players and for past ticks. `Game.execute` checks credits, cell and tower state and rejects the command the same way on every device. From a guest, `NetworkMatch.accept` takes only commands for the guest's own player. Only the host may let another player surrender, for example after a lost connection. |
| Setup from the host | `Rules.isPlausible` checks each value against a range. Names are cut to 24 characters without line breaks (`MatchSetup.cleanName`). |
| Host handover | Packets and surrender ticks are only accepted for players of this game. |
| Round trip measurement | Pings outside a plausible clock range are not answered. Round trips outside 0 to 30 s are dropped. |
| Game Center values | Percentages and scores are limited to their range. |
| Map files | At most 64 KB are read. A map must pass every rule of `CustomMap` (path on the edge, 20 to 120 cells, at most 4 jumps …). A broken file in the store is skipped and logged. |
| Map of a round | `MatchMap.resolve` checks the map text like a received file. The text must also give the announced `u:` ID. Otherwise the guest leaves the round (`invalidMap`, `mapMismatch`). |
| Saved game | Simulation version and plausible rules are checked. The replay must end with all inputs used. |

The robustness tests (`RobustnessTests.swift`) feed broken values into these checks.

## 8.4 Pause, leaving and lost connections

There is no referee. The host settles everything that must be settled once.

| Event | Rule |
|---|---|
| A player pauses (also by going to the background) | Pauses on all devices. Only that player can resume. Then a countdown of 3 s (1 s after a pause under 5 s). |
| Pause longer than 1 minute | The host sends `pauseExpired`. The player who paused is out. |
| Two players pause at the same moment | The pause that reached the host first counts. |
| A guest leaves | The guest surrenders in the host's next bundle. The others go on. |
| The host leaves | Host handover (section 6.5). |
| Connection to the last opponent lost | Game Center: the device that was online wins (section 6.4). Nearby: no winner. |


Pause and host handover are state machines in the core, with transitions as pure functions of state and
time (`NetworkMatch.Pause` in `NetworkMatch+Pause.swift`, `Migration` in
`NetworkMatch+Handover.swift`). `NetworkMatch` only checks who may trigger a transition (e.g. only the host settles whose pause counts).
`MatchStateTests` checks every transition without a network.

```mermaid
stateDiagram-v2
    [*] --> running
    running --> paused : paused
    paused --> countdown : resumed (1 s after a pause under 5 s, otherwise 3 s)
    paused --> countdown : expired after 60 s, the player who paused is out
    countdown --> paused : paused again by the same player, time paused counts on
    countdown --> running : countdown over
```

Handover: the first candidate becomes host, all others its guests. A guest that cannot reach it within
6 s, or gets no answer within 15 s, tries the next candidate. The new host waits at most 12 s for the
others. No candidate left: the handover has failed.

## 8.5 Energy efficiency

Measured on a real iPhone with the Instruments Power Profiler and Time Profiler, since round 5 also in the
Simulator on the Mac (`tools/energy/mac.sh`: two versions alternately, instructions of the app process).
Results: [`docs/energy.md`](../../energy.md). Five rules:

1. Measure before changing. The largest saving in round 1 was unexpected: 22 button labels were
   localized again 20 times a second. Only the Time Profiler showed it.
2. Judge by the whole device. 20 % less app CPU was only about 4 % less iPhone power in a game. Display,
   radio and system base load use most of it.
3. Lower the frame rate where nothing moves fast: start screen 30 instead of 60 fps, idle clock rate
   during a pause, boards at 30 fps in Low Power Mode.
4. Game feel before energy. A bundle every 2 or 4 ticks saved up to 61 % of Wi-Fi bytes, but the game
      stalled now and then (every 4 ticks: in more than half of all seconds). So a bundle every tick (ADR-6).
5. Compute only what changes. Views observe only the values they show, boards stop drawing behind the
   result, the start screen background pauses under the introduction. Round 5: 20 % fewer instructions
   in a game, 98 % fewer on the result screen. `LiveScreenTests` and `BoardsAtRestTests` make sure
   nothing stands still that should move.

The evaluation after a game rates each defense by defense rate, utilization and defense share.

## 8.6 Localization

- English is the source language, German the translation in `Localizable.xcstrings`.
- A flag on the start screen switches the language, default is the device language. `L("…")` in
  `AppLanguage.swift` looks up a text.
- `tools/strings/normalize.swift` writes the catalog in Xcode's layout. Otherwise Xcode rewrites the whole
  file after a script change.

## 8.7 Versions and compatibility

| Number | Meaning | Example |
|---|---|---|
| Major | 1 since the App Store release | 1 |
| Minor M | `NetMessage.protocolVersion` − 7. Changes when network play breaks. Same minor version always plays together. | Protocol 9 = 1.2 |
| Patch P | Counts the commits within a minor version, starting at 0 | 1.2.3 |
| Build B | Counts all commits | 72 |

`./build.sh commit` sets all four numbers and tags the first commit of a minor version. Game Center
(`playerGroup`) and Bonjour (`CS<protocol>-…`) only match the same protocol version. Meeting another
version, the app says which side is newer. It does not ask for an update: the newer version may not be
in the App Store yet.

Since protocol 9 (version 1.2) online games use the same computer opponents as games on one device
(simulation version 10).

## 8.8 Feature switches

`Features.swift` holds switches for unfinished functions. Their entry points appear only when switched on.

| Switch | Value |
|---|---|
| `customMaps` | On in all builds since version 1.2 |
| `customMapCloudSync` | Off until the iCloud capability is set up |
| `onlinePresence` | On (online count through CloudKit) |
| `CSGameCenter` (Info.plist) | Switches sign-in, leaderboards, achievements and online games on |

## 8.9 Testing

| Level | Tool | Content |
|---|---|---|
| Unit and component tests of the core | `swift test -c release` in `CreepSmashCore` (226 tests, 6 of them for `CreepSmashMapArt`) | Rules against values of the original map "Blue", towers, creeps, bots, lobby, lockstep with simulated transports, pause and handover states, handover, map rules, editor, saved games, robustness |
| Reference games | `ReferenceGameTests` with `ReferenceGames.json` | Whole games with fixed inputs. Their course and checksums must not change within a simulation version. |
| Message format | `MessageFormatTests` with `MessageFormat.json` | The recorded wire format of every network message. A change shows up as a failing test and needs a new protocol version. |
| App tests | `./build.sh uitest`: `CreepSmashTests`, `CreepSmashUITests` | 7 screen snapshots on three device sizes (iPhone 667 × 375 and 956 × 440 points, iPad 1376 × 1032 points), unit tests of `GameHUD`, live screens compared pixel by pixel (`LiveScreenTests`), boards at rest, result panel, launch scenarios, rematch, the Game Center rules and the scorekeeping with test services (`TestServices`), 3 XCUITest flows |
| Online scenarios | `./build.sh scenario` | Simulators play rematch, pause, pause limit, lost connection and a guest leaving. Screenshots and network log per device. |
| Network games on one Mac | `./build.sh duo`, `play`, `quad`, `quad hostquit` | Two to four simulators play each other over Bonjour with the autopilot. Screenshots at the end. |
| Online games | TestFlight builds with `NETLOG=1` on real devices | Game Center works only on real devices. The network log shows waiting time, round trip, input delay and traffic per second. |
| Energy | `tools/energy/measure.sh`, `online.sh` (iPhone), `mac.sh` (Simulator) | The same scenes every time. On the Mac with fixed seed, map and autopilot, compiled only with `ENERGY`. |

Lockstep tests connect several `NetworkMatch` instances through in-memory transports. All must reach the
same checksum, also after a host handover.

## 8.10 Diagnostics

No server, so no central log. Test builds with `NETLOG` write a line per event and per second of play to
`Documents/netlog.txt`: tick, waiting time, lead of the others' packets, host, round trip, input delay,
messages and bytes sent. Testers send the file from the options. App Store builds write nothing.

## 8.11 Privacy

No personal data, no tracking, no own account (Game Center signs the player in). Server requests besides
Game Center:

| Request | When | Data |
|---|---|---|
| Online count (CloudKit) | Every 30 s while the app is open | Anonymous entry: random ID (new at every start), time, protocol version, search for random opponents. It is deleted on leaving. |
| Online check (6.4) | After a lost connection | None |
| Note on a new version (`UpdateHint`, `itunes.apple.com`) | At most once a day, only in the App Store version | Bundle ID and country |

`PrivacyInfo.xcprivacy` declares `UserDefaults` and, for the online count, product interaction (not linked to
the player, no tracking).

## 8.12 Generated assets

Graphics, sounds, music and maps come from scripts, not drawn by hand:

| Asset | Script |
|---|---|
| 14 maps (pictures and `BuiltInMaps.swift`) | `tools/maps/generate.py`, `tools/maps/embed.py` |
| Tower and creep sprites | `tools/sprites/sprites.py` |
| Sound effects | `tools/sounds/sfx.py` |
| Music | `tools/music/compose.py` |
| Logo and app icon | `tools/logo/logo.py`, `tools/logo/icon.py` |

So every asset is under the MIT License and every change is reproducible.

## 8.13 Services and dependencies

Game Center, records, sounds, music, the route to the map workshop and the inbox for received maps exist
once per app. `AppServices.live` in `Services.swift` creates them. Only there does `.shared` appear.
Exceptions: `OnlinePresence` is used directly through `.shared`. The sound classes in `SoundManager.swift`
also access each other this way.

| Consumer | How it gets the services |
|---|---|
| Views | From the SwiftUI environment, which `CreepSmashApp` fills with `.services(.live)` |
| `GameController`, `Scorekeeper`, `OnlineRound`, `Matchmaker` | Through their initializers, as small protocols: `RecordKeeping`, `GameCenterRounds`, `GameSounds` |
| Tests | `TestServices`: records in memory, no Game Center, no sound. Keeps what the game reports for the test to check. |
| Previews | Sound and music are optional in the environment. Without them a preview is silent. |

Each protocol holds only what its consumers need. `GameCenterRounds`, for example, reports a game, ends an
online round and looks for players, but has no sign-in.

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
