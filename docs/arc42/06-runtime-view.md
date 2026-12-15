# 6 Runtime view

> **arc42:** Describes concrete behavior and interactions of the system's building blocks in form of
> scenarios. ([docs.arc42.org/section-6](https://docs.arc42.org/section-6/))

The scenarios were chosen because they show the decisions from section 9 at work: the game loop, the
start of an online game, a lockstep tick with a host, two ways a connection can end and continuing a
saved game.

## 6.1 Game loop on one device

`GameController` runs on the main thread. A `CADisplayLink` calls it on each display refresh (60 Hz,
30 Hz in Low Power Mode). The game itself advances in fixed ticks of 50 ms.

```mermaid
sequenceDiagram
    participant DL as CADisplayLink
    participant GC as GameController
    participant M as Match
    participant G as Game
    participant FX as EffectStore and SoundManager

    DL->>GC: frame(timestamp)
    GC->>GC: accumulator += elapsed time (at most 0.25 s)
    loop while accumulator >= 50 ms and at most 5 ticks
        GC->>GC: remember creep positions (for interpolation)
        GC->>M: advance()
        alt commands of all players for this tick are there
            M->>G: step()
            G-->>GC: events (shot, creep killed, life lost …)
            GC->>FX: effects and sounds for the events
        else waiting for another device
            M-->>GC: false
            GC->>GC: accumulator = 0, show "Waiting for …" after 0.5 s
        end
    end
    GC->>GC: update HUD, save every 30 s of play
    Note over GC: BoardView draws between two ticks<br/>with interpolated creep positions
```

The limit of five ticks per frame keeps a slow frame from starting a long catch-up. After a stall the game
continues at normal speed instead of racing.

## 6.2 Start of an online game through Game Center

Player A invites a friend. The device of player A opens the round and becomes the host.

```mermaid
sequenceDiagram
    actor A as Player A (inviter)
    participant AppA as CreepSmash A
    participant GK as Game Center
    participant AppB as CreepSmash B
    actor B as Player B

    A->>AppA: Online, invite friend, choose map
    AppA->>GK: GKMatchRequest (playerGroup = protocol version)
    GK-->>B: invitation
    B->>AppB: accept
    GK-->>AppA: GKMatch
    GK-->>AppB: GKMatch
    Note over AppA,AppB: GameCenterSession waits until all players<br/>are connected (at most 30 s)
    AppA->>AppB: MeshLink claim: A opens the round
    AppB->>AppA: MeshLink claim: B does not open it
    Note over AppA,AppB: both elect A as host without further messages
    AppB->>AppA: hello(protocolVersion, name)
    AppA->>AppB: lobby(seats)
    A->>AppA: give free seats to computers, start
    AppA->>AppB: welcome(MatchSetup, player 1)
    Note over AppA,AppB: both create NetworkMatch and Game<br/>with the same map, rules, names and seed
```

The setup contains the map, the rules, the names, the computer seats and the seed of the computer
opponents. Guests check every value of it (`Rules.isPlausible`, `MatchSetup.cleanName`) before they use it.

A round nearby runs the same lobby messages over TCP. Only the discovery is different: the host advertises
a Bonjour service with the code in its name, guests browse for it.

## 6.3 One lockstep tick with three people

Player 0 is the host. Guests are connected only to the host. Every device sends one bundle per tick: "my
commands up to tick T". Most bundles are empty.

```mermaid
sequenceDiagram
    participant G1 as Guest 1
    participant H as Host (player 0)
    participant G2 as Guest 2

    Note over G1: player taps "build tower" in tick 100<br/>input delay 5 ticks
    G1->>H: inputs(upTo 105, [build tower at tick 105])
    H->>G2: forwards the bundle of guest 1
    H->>G1: inputs(upTo 105, [])
    H->>G2: inputs(upTo 105, [])
    G2->>H: inputs(upTo 105, [])
    H->>G1: forwards the bundle of guest 2
    Note over G1,G2: each device computes tick 105 once it has<br/>the bundles of all people still in the game
    Note over G1,G2: all execute "build tower" in tick 105,<br/>check credits and cell in the same way
```

Each device chooses its own input delay from the round trip it measures (ping and pong inside the
bundles). With two people it uses half the round trip, from three people on the full round trip, because
messages between guests pass the host. The delay is at least 4 and at most 8 ticks. In the test games it
was 4 to 5 ticks (0.2 to 0.25 s).

Every 20 ticks the bundles carry a checksum of the game state. If a guest's checksum differs from the
host's, the host sends `desynced` and the game stops on all devices.

## 6.4 The connection to the last opponent drops without a goodbye

Without a server, both devices only detect that the other one is gone. Each would count the other's
surrender and show a win. In a Game Center round the device that was online all along wins.

```mermaid
sequenceDiagram
    participant A as Device A (online)
    participant B as Device B (network lost)
    participant CC as ConnectionCheck on A
    participant Apple as www.apple.com

    B--xA: connection drops
    A->>A: NetworkMatch status connectionLost, game stands still
    A->>CC: was this device online?
    CC->>CC: no network outage and no time<br/>in the background in the last 60 s?
    CC->>Apple: GET /library/test/success.html
    Apple-->>CC: 200, expected content
    CC-->>A: online
    A->>A: opponentsGone(): B surrenders, A wins
    Note over B: B has no network or was in the background:<br/>the round ends without a winner on B
```

In a round nearby the check is not made. Both devices are usually online, so the check would not show who
caused the drop. That round ends without a winner.

## 6.5 Host handover

The host leaves while at least two other people still play. The game stops on all devices with the
message "… is gone, the connection is being rebuilt".

```mermaid
sequenceDiagram
    participant H as Old host (player 0)
    participant N as Player 1 (new host)
    participant G as Player 2

    H--xN: connection lost
    H--xG: connection lost
    Note over N,G: the person with the lowest player number<br/>still in the round takes over
    N->>N: advertise CS8-M-K7QX2-1 (nearby, code K7QX2)<br/>or wait on the handover channel (Game Center)
    G->>N: connect (a candidate not reachable within 6 s is skipped)
    G->>N: resync(next tick, packets of the last 200 ticks)
    N->>N: merge the packets of all devices
    N->>G: resume(missing packets, H drops out in tick T)
    Note over N,G: 3 s countdown, then both go on from the same state
```

Tick T lies after the last tick for which any device has a packet of the old host. It is never before a
tick that a device has already computed. A device that finds nobody within 12 s ends the round for itself
and does not win.

## 6.6 Continuing a saved game

A game against the computer is saved at every pause, every 30 seconds and when the player chooses
"Continue later". Only the setup and the player's inputs are stored.

```mermaid
sequenceDiagram
    actor P as Player
    participant Menu as MenuView
    participant Store as SavedGameStore
    participant LM as LocalMatch
    participant G as Game

    P->>Menu: Continue game
    Menu->>Store: load()
    Store-->>Menu: SavedGame (simulation version, map, rules, seed, inputs)
    Menu->>LM: LocalMatch(restoring: saved)
    alt simulation version differs or the map is unknown
        LM-->>Menu: nil, the saved game is dropped
    else same version
        loop until the saved tick
            LM->>LM: issue() the player's inputs of this tick
            LM->>G: advance(): the bots compute the same commands as before, step()
        end
        LM-->>P: game appears paused at the saved state
    end
```

The core is compiled with optimization also in debug builds, so the replay of a long game takes only a
moment.
