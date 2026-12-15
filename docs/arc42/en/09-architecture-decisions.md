# 9 Architecture decisions

Each decision is written as a short Architecture Decision Record (ADR) with context, decision,
alternatives and consequences. The list starts with the decisions that shape the most code.

| ADR | Decision | Status | Date |
|---|---|---|---|
| [ADR-1](#adr-1-no-server-one-device-is-the-host) | No server, one device is the host | accepted | 2026-10-05 |
| [ADR-2](#adr-2-lockstep-instead-of-sending-the-game-state) | Lockstep instead of sending the game state | accepted | 2026-10-05 |
| [ADR-3](#adr-3-integer-arithmetic-in-the-game-core) | Integer arithmetic in the game core | accepted | 2026-10-05 |
| [ADR-4](#adr-4-game-core-as-a-swift-package-without-ui) | Game core as a Swift package without UI | accepted | 2026-10-05 |
| [ADR-5](#adr-5-game-center-for-online-play-bonjour-nearby) | Game Center for online play, Bonjour nearby | accepted | 2026-10-22 |
| [ADR-6](#adr-6-a-bundle-every-tick) | A bundle every tick | accepted | 2026-11-12 |
| [ADR-7](#adr-7-host-handover-instead-of-ending-the-round) | Host handover instead of ending the round | accepted | 2026-10-13 |
| [ADR-8](#adr-8-the-device-that-is-online-wins-after-a-lost-connection) | The device that is online wins after a lost connection | accepted | 2026-11-09 |
| [ADR-9](#adr-9-saved-games-store-inputs-not-state) | Saved games store inputs, not state | accepted | 2026-10-09 |
| [ADR-10](#adr-10-all-assets-new-under-the-mit-license) | All assets new, under the MIT License | accepted | 2026-10-07 |
| [ADR-11](#adr-11-services-through-one-composition-root) | Services through one composition root | accepted | 2026-12-15 |

---

## ADR-1: No server, one device is the host

Status: accepted, 2026-10-05

**Context.** The original from 2008 had a Java server with a lobby. It assigned each action an execution
round, sent it to all clients and set the pace. Operating it was a burden: someone had to patch it, restart
it and fix it. The students who built it left after the semester. The remake has one developer and should
run for years without a service.

**Decision.** There is no server. Each device computes the whole game. In every round one device is the
host: the one that invites or creates the code, otherwise the one with the smallest ID. Guests connect only
to the host (star). The host forwards the guests' bundles and settles everything that must be settled once:
who is out after a lost connection or an expired pause and whose pause counts.

**Alternatives.**

| Alternative | Why not |
|---|---|
| Own server, as in 2008 | Operations, costs, updates and security for as long as the game exists |
| Hosted backend (Firebase, PlayFab, Photon …) | Accounts, data protection and dependence on a provider. The app would no longer be free of data collection. |
| Full mesh, every device sends to every device | Simpler forwarding, but no single place that settles surrender and pause. Every rule would need agreement between all devices. |

**Consequences.**

- (+) No operating costs, no service to maintain. The App Store lists the app as collecting no data.
- (+) Computer opponents cause no traffic, because every device computes them.
- (−) The host sends more: with two human guests 80 messages per second instead of 20.
- (−) Messages between guests take two hops. The input delay with three or four people is based on the
  full round trip.
- (−) Leaving the host needs a handover (ADR-7). A split network leads to two games (section 11).

## ADR-2: Lockstep instead of sending the game state

Status: accepted, 2026-10-05

**Context.** A game has up to four boards with many creeps, towers and projectiles. Sending this state 20
times a second would cost bandwidth and energy. The original already used lockstep with a server.

**Decision.** Only commands are sent, each with the tick in which it takes effect (current tick plus input
delay). A device computes tick t only when it has the commands of all people still in the game for t. Each
command is checked when it executes, the same way on every device.

**Alternatives.** Sending the state (authoritative host): the messages would be larger. The guests would
need prediction and correction for a smooth picture. Sending deltas: complex and still larger than commands.

**Consequences.**

- (+) Small messages: about 740 bytes per second and direction in a real game.
- (+) Cheating by sending a wrong state is not possible. An invalid command is dropped on every device.
- (−) The simulation must be bit-identical on all devices (ADR-3). Every change to it breaks
  compatibility (section 8.7).
- (−) The slowest device sets the pace. If a bundle is late, everyone waits.

## ADR-3: Integer arithmetic in the game core

Status: accepted, 2026-10-05

**Context.** Lockstep needs the same result on every device. Floating point results can differ between
compilers, optimization levels and processors, for example with fused multiply-add.

**Decision.** The core computes with integers only. Positions are in milli-pixels, distances use an integer
square root, rocket speeds are scaled integers. Angles and drawing are computed in the app.

**Alternatives.** `Double` with strict rules: hard to guarantee across compiler versions. Fixed-point
library: an extra dependency for what plain `Int` already does.

**Consequences.**

- (+) Devices with different processors (iPhone, iPad, Mac) compute the same game. The checksum every 20
  ticks would show a difference.
- (−) Formulas from the original with `double` (splash falloff, rocket acceleration) had to be rewritten.
  Rounding must stay the same in every version.

## ADR-4: Game core as a Swift package without UI

Status: accepted, 2026-10-05

**Context.** Rules, simulation, bots and the network protocol must be testable without a device and
without a simulator. The same code runs in the app and in two app extensions.

**Decision.** Everything that must compute the same on every device lies in the Swift package
`CreepSmashCore`. It does not import SwiftUI, GameKit or the Network framework. The app provides the
`Transport` implementations and the UI.

**Alternatives.** Core files directly in the app target: no compiler check that the core stays free
of UI and network code. The tests need a simulator. An Xcode framework target: the same separation, but
the tests also run only through Xcode.

**Consequences.**

- (+) `swift test` runs 214 tests on the Mac in a few seconds. Network games of several devices run inside
  one test with in-memory transports.
- (+) The map extensions `MapPreview` and `MapThumbnail` reuse map parsing and drawing.
- (−) Without optimization, replays in the tests take about 13 times longer. `build.sh` therefore tests with
  `swift test -c release`.

## ADR-5: Game Center for online play, Bonjour nearby

Status: accepted, 2026-10-22

**Context.** Players must find each other over the internet, behind routers and mobile networks, without a
server of the developer's own.

**Decision.** Online play uses Game Center: invitations, random opponents and party codes (iOS 26).
Messages go through `GKMatch` in mode `.reliable`. The protocol version is the `playerGroup`, so only
compatible devices meet. Nearby play uses Bonjour and TCP. Both paths end in the same `Transport` interface,
so lobby, game and handover are the same code.

**Alternatives.** Epic Online Services or similar: accounts and a privacy policy with data collection.
WebRTC with an own signaling server: a server again. `.unreliable` mode with own retransmission: lockstep
cannot lose a command, so it would rebuild what `.reliable` provides.

**Consequences.**

- (+) Sign-in, NAT traversal and relaying cost nothing and need no code of the developer's own.
- (+) In test games across 600 km the median round trip was 74 to 122 ms.
- (−) Only Apple devices. Android players could not play with iPhone players.
- (−) Random opponents are only found if they search at the same moment.
- (−) Game Center does not run in the simulator. Every online test needs two devices and two accounts.

## ADR-6: A bundle every tick

Status: accepted, 2026-11-12

**Context.** Protocol 7 sent one packet per tick, also empty ones. The online game cost about 13 % more
battery than a game against the computer, because the Wi-Fi radio could hardly sleep. Sending a bundle only
every few ticks lets the radio sleep longer.

**Decision.** Each device sends a bundle every tick, 20 per second. Protocol 8 made the bundles shorter
(short JSON keys, empty fields left out, checksums inside the bundles). The input delay follows the measured
round trip, at most 8 ticks.

**Alternatives (measured).**

| | every tick (protocol 7) | every 2 ticks | every 4 ticks |
|---|---:|---:|---:|
| Wi-Fi bytes in 2 minutes | 1,139 KB | 774 KB | 445 KB |
| Extra battery for online | +13 % | +9 % | +5 % |
| Time the game waited in 112 s | 0 | 1.0 s | 5.9 s |

**Consequences.**

- (+) The game did not wait once in the final measurement. In real games over Game Center each device
  waited at most 0.25 s in 13 minutes.
- (+) With the shorter messages the extra battery for online play dropped to about 3 % (single
  measurement).
- (−) Part of the possible energy saving is given up. Game feel has priority over energy (quality goal 1
  before 4).

## ADR-7: Host handover instead of ending the round

Status: accepted, 2026-10-13

**Context.** With three or four people, the host may leave, crash or lose the network. Ending the round for
everyone would punish the players who are still there.

**Decision.** The person with the lowest player number still in the round becomes the new host. Every
device keeps the packets of the last 200 ticks and sends them to the new host (`resync`). The new host
merges them and sends back the missing packets and the tick in which each absent player surrenders
(`resume`). After a 3-second countdown all go on from the same state.

**Alternatives.** End the round for all: simple, but annoying in a 15-minute game. GameKit's
`chooseBestHostingPlayer`: picks a host by connection quality, but does not solve the transfer of the state.

**Consequences.**

- (+) A crash of one device does not end the game for the others.
- (−) The most complex part of the protocol, with time limits (6 s per candidate, 12 s for the new host).
- (−) If the network splits into two groups, each group continues its own game.

## ADR-8: The device that is online wins after a lost connection

Status: accepted, 2026-11-09

**Context.** If the connection to the last opponent drops without a goodbye, each device only detects that the
other one is gone. Both would count the other's surrender and both would win. A player could win by
switching off the network.

**Decision.** In a Game Center round the device checks itself. It must have had no network outage and no
time in the background within the last 60 s. A request to a test page at Apple must succeed. If both
hold, the device wins.
Otherwise the round ends without a winner. In a round nearby nobody wins. Exception in every kind of round: the connection drops during the opponent's pause (their app went to the background). Then the opponent left: the game goes on here at once, the one who went away gets no result.

**Alternatives.** Nobody wins in every case: fair, but the player who stayed gets nothing. A server as
referee: excluded by ADR-1.

**Consequences.**

- (+) Switching off the network or closing the app does not win the game.
- (−) One request to `www.apple.com` after a lost connection. It sends no data, but it is a dependency.

## ADR-9: Saved games store inputs, not state

Status: accepted, 2026-10-09

**Context.** A game against the computer should be continued after the app was closed. The state of four
boards with bots, their plans and their styles is large and changes with every version.

**Decision.** A saved game contains the setup (map, rules, names, seed, simulation version) and the
player's inputs with their ticks. Continuing replays the game from tick 0. Because the simulation is
deterministic, the bots compute the same commands as before.

**Alternatives.** Storing the whole state with `Codable`: every type of the core, including the bots'
plans, would need a stable file format across versions. Not saving at all: a game against the computer
would be lost whenever iOS ends the app in the background.

**Consequences.**

- (+) Small files, no serialization of the bots' internal state.
- (+) The same mechanism allows exact replays in tests.
- (−) A saved game of another simulation version cannot be continued and is dropped.
- (−) Replaying a long game takes time. `build.sh` therefore also builds debug versions of the app with
  optimization (`-O`).

## ADR-10: All assets new, under the MIT License

Status: accepted, 2026-10-07

**Context.** The original is under the GPLv3. The GPLv3 is considered incompatible with the App Store terms.
The ten authors could not be reached for a license change.

**Decision.** Nothing of the original is taken over. Code, graphics, sounds, music and maps are new. They
are generated by scripts in `tools/` (section 8.12). The remake is under the MIT License. Only the rules and values come from the original. The tests use the path points of the original map "Blue" to check the rules.

**Consequences.**

- (+) The app can be published in the App Store.
- (+) Every asset can be regenerated and changed by editing a script.
- (−) The look differs from the original. The meaning of the colors (tower level, creeps that cannot be
  slowed) was kept so that players of the original recognize the units.

## ADR-11: Services through one composition root

Status: accepted, 2026-12-15

**Context.** Game Center, records, sounds and the map inbox exist once per app. Until December 2026 views
and models reached them through `.shared` wherever they needed them. Tests of the scorekeeping could not
run without the real Game Center and the real record of the device.

**Decision.** `AppServices.live` creates the services. `.shared` appears only there. Views
read them from the SwiftUI environment. Models get them through their initializers as small protocols
(`RecordKeeping`, `GameCenterRounds`, `GameSounds`). Details in section 8.13.

**Alternatives.** Keep the singletons: least code, but no tests of the models without side effects. A
dependency injection framework: more than an app with six services needs. It would also add a dependency.

**Consequences.**

- (+) `GameController`, `Scorekeeper`, `OnlineRound` and `Matchmaker` can be tested with `TestServices`.
- (+) Which model uses which service is visible in its initializer.
- (−) A new service needs an entry in `AppServices` and, for views, in `.services(_:)`.
