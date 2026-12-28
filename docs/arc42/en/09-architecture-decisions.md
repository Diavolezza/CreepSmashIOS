# 9 Architecture decisions

Short ADRs: context, decision, alternatives, consequences. Ordered by how much code they shape.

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
| [ADR-12](#adr-12-online-count-through-cloudkit) | Online count through CloudKit | accepted | 2026-12-16 |

---

## ADR-1: No server, one device is the host

Status: accepted, 2026-10-05

**Context.** The 2008 original had a Java server with a lobby. It assigned each action an execution round,
sent it to all clients and set the pace. Someone had to patch, restart and fix it. The students who built it
left after the semester. The remake has one developer and must run for years without a service.

**Decision.** No server. Each device computes the whole game. One device per round is the host: the one
that invites or creates the code, otherwise the smallest ID. Guests connect only to the host (star). The host
forwards the guests' bundles and settles what must be settled once: who is out after a lost connection or an
expired pause, whose pause counts.

**Alternatives.**

| Alternative | Why not |
|---|---|
| Own server, as in 2008 | Operations, costs, updates, security for the life of the game |
| Hosted backend (Firebase, PlayFab, Photon …) | Accounts, data protection, dependence on a provider. No longer free of data collection. |
| Full mesh | Simpler forwarding, but nobody to settle surrender and pause. Every rule would need agreement of all devices. |

**Consequences.**

- (+) No operating costs, no service. App Store: no data collected.
- (+) Computer opponents cause no traffic: every device computes them.
- (−) The host sends more: 80 messages per second with two human guests instead of 20.
- (−) Guest to guest takes two hops. With three or four people the input delay uses the full round trip.
- (−) If the host leaves, a handover is needed (ADR-7). A split network leads to two games (section 11).

## ADR-2: Lockstep instead of sending the game state

Status: accepted, 2026-10-05

**Context.** Up to four boards with many creeps, towers and projectiles. Sending this state 20 times a
second costs bandwidth and energy. The original already used lockstep with a server.

**Decision.** Only commands are sent, each with the tick in which it takes effect (current tick plus input
delay). A device computes tick t only with the commands of all people still in the game for t. Each command
is checked on execution, the same way on every device.

**Alternatives.** Sending the state (authoritative host): larger messages, guests need prediction and
correction. Sending deltas: complex and still larger than commands.

**Consequences.**

- (+) Small messages: about 740 bytes per second and direction in a real game.
- (+) No cheating by sending a wrong state. An invalid command is dropped on every device.
  Section 11 (R9) lists what a modified app can still do.
- (−) The simulation must be bit-identical everywhere (ADR-3). Every change to it breaks compatibility
  (section 8.7).
- (−) The slowest device sets the pace. A late bundle makes everyone wait.

## ADR-3: Integer arithmetic in the game core

Status: accepted, 2026-10-05

**Context.** Lockstep needs the same result on every device. Floating point can differ between compilers,
optimization levels and processors (fused multiply-add).

**Decision.** The core uses integers only: positions in milli-pixels, an integer square root, rocket speeds
as scaled integers. Angles and drawing are computed in the app.

**Alternatives.** `Double` with strict rules: hard to guarantee across compiler versions. Fixed-point
library: an extra dependency for what `Int` already does.

**Consequences.**

- (+) iPhone, iPad and Mac compute the same game. The checksum every 20 ticks would show a difference.
- (−) Formulas of the original with `double` (splash falloff, rocket acceleration) had to be rewritten.
  Rounding must stay the same in every version.

## ADR-4: Game core as a Swift package without UI

Status: accepted, 2026-10-05

**Context.** Rules, simulation, bots and network protocol must be testable without device or simulator.
The same code runs in the app and in two app extensions.

**Decision.** Everything that must compute the same on every device lies in the Swift package
`CreepSmashCore`. No SwiftUI, GameKit or Network framework in it. The app provides the `Transport`
implementations and the UI.

**Alternatives.** Core files in the app target: no compiler check that the core stays free of UI and
network code, tests need a simulator. Xcode framework target: same separation, but tests only through Xcode.

**Consequences.**

- (+) `swift test` runs 226 tests on the Mac in seconds. Network games of several devices run in one test
  with in-memory transports.
- (+) The extensions `MapPreview` and `MapThumbnail` reuse map parsing and drawing.
- (−) Unoptimized, replays in the tests take about 13 times longer. `build.sh` tests with
  `swift test -c release`.

## ADR-5: Game Center for online play, Bonjour nearby

Status: accepted, 2026-10-22

**Context.** Players must find each other over the internet, behind routers and mobile networks, without a
server of the developer.

**Decision.** Online: Game Center with invitations, random opponents and party codes (iOS 26). Messages via
`GKMatch` in mode `.reliable`. The protocol version is the `playerGroup`, so only compatible devices meet.
Nearby: Bonjour and TCP. Both end in the same `Transport` interface, so lobby, game and handover are the
same code.

**Alternatives.** Epic Online Services or similar: accounts, privacy policy with data collection. WebRTC
with own signaling: a server again. `.unreliable` with own retransmission: lockstep cannot lose a command,
so this would rebuild `.reliable`.

**Consequences.**

- (+) Sign-in, NAT traversal and relaying for free, without own code.
- (+) Test games across 600 km: median round trip 74 to 122 ms.
- (−) Apple devices only. No cross-play with Android.
- (−) Random opponents are found only if they search at the same moment.
- (−) No Game Center in the simulator. Every online test needs two devices and two accounts.

## ADR-6: A bundle every tick

Status: accepted, 2026-11-12

**Context.** Protocol 7 sent one packet per tick, also empty ones. Online cost about 13 % more battery than
a game against the computer: the Wi-Fi radio could hardly sleep. Bundles every few ticks would let it sleep
longer.

**Decision.** One bundle every tick, 20 per second. Protocol 8 made bundles shorter: short JSON keys, empty
fields left out, checksums inside. The input delay follows the measured round trip, at most 8 ticks.

**Alternatives (measured).**

| | every tick (protocol 7) | every 2 ticks | every 4 ticks |
|---|---:|---:|---:|
| Wi-Fi bytes in 2 minutes | 1,139 KB | 774 KB | 445 KB |
| Extra battery for online | +13 % | +9 % | +5 % |
| Time the game waited in 112 s | 0 | 1.0 s | 5.9 s |

**Consequences.**

- (+) No waiting in the final measurement. Real Game Center games: each device waited at most 0.25 s in
  13 minutes.
- (+) Shorter messages: extra battery for online down to about 3 % (single measurement).
- (−) Part of the possible saving is given up. Game feel before energy (quality goal 1 before 4).

## ADR-7: Host handover instead of ending the round

Status: accepted, 2026-10-13

**Context.** With three or four people the host may leave, crash or lose the network. Ending the round
would punish those still there.

**Decision.** The lowest player number still in the round becomes host. Every device keeps the packets of
the last 200 ticks and sends them to the new host (`resync`). The new host merges them and returns the
missing packets and the tick in which each absent player surrenders (`resume`). After a 3-second countdown
all go on from the same state.

**Alternatives.** End the round for all: simple, but annoying in a 15-minute game. GameKit's
`chooseBestHostingPlayer`: picks a host, but does not transfer the state.

**Consequences.**

- (+) One crashed device does not end the game for the others.
- (−) The most complex part of the protocol, with time limits (6 s per candidate, 12 s for the new host).
- (−) A split network leads to two games.

## ADR-8: The device that is online wins after a lost connection

Status: accepted, 2026-11-09

**Context.** If the last opponent drops without a goodbye, each device only sees that the other is gone.
Both would count the other's surrender and win. Switching off the network would win the game.

**Decision.** In a Game Center round the device checks itself: no network outage and no time in the
background in the last 60 s, plus a successful request to a test page at Apple. Then it wins, otherwise nobody
wins. Nearby: nobody wins.
Exception in every kind of round: the connection drops during the opponent's pause (their app went to the
background). Then the opponent left: the game goes on here at once, the one who went away gets no result.

**Alternatives.** Nobody wins in every case: fair, but the player who stayed gets nothing. A server as
referee: excluded by ADR-1.

**Consequences.**

- (+) Switching off the network or closing the app does not win.
- (−) One request to `www.apple.com` after a lost connection. No data sent, but a dependency.

## ADR-9: Saved games store inputs, not state

Status: accepted, 2026-10-09

**Context.** A game against the computer must survive closing the app. The state of four boards with bots,
their plans and styles is large and changes with every version.

**Decision.** A saved game holds the setup (map, rules, names, seed, simulation version) and the player's
inputs with ticks. Continuing replays from tick 0. The simulation is deterministic, so the bots compute the
same commands again.

**Alternatives.** Whole state with `Codable`: every core type, including bot plans, would need a stable file
format across versions. Not saving: the game is lost whenever iOS ends the app in the background.

**Consequences.**

- (+) Small files, no serialization of bot internals.
- (+) Same mechanism gives exact replays in tests.
- (−) A saved game of another simulation version is dropped.
- (−) Replaying a long game takes time. `build.sh` builds debug versions with `-O`.

## ADR-10: All assets new, under the MIT License

Status: accepted, 2026-10-07

**Context.** The original is under the GPLv3, considered incompatible with the App Store terms. The ten
authors could not be reached for a license change.

**Decision.** Nothing of the original is taken over. Code, graphics, sounds, music and maps are new,
generated by scripts in `tools/` (section 8.12). The remake is under the MIT License. Only rules and values
come from the original. The tests use the path points of the original map "Blue" to check the rules.

**Consequences.**

- (+) The app can be in the App Store.
- (+) Every asset can be changed by editing its script.
- (−) The look differs from the original. The meaning of colors (tower level, creeps that cannot be slowed)
  was kept, so players of the original recognize the units.

## ADR-11: Services through one composition root

Status: accepted, 2026-12-15

**Context.** Game Center, records, sounds and the map inbox exist once per app. Until December 2026 views
and models reached them through `.shared`. Tests of the scorekeeping needed the real Game Center and the
real record of the device.

**Decision.** `AppServices.live` creates the services. `.shared` appears only there. Views read them from
the SwiftUI environment. Models get them through their initializers as small protocols (`RecordKeeping`,
`GameCenterRounds`, `GameSounds`). Details in section 8.13.

**Alternatives.** Keep the singletons: least code, but no tests without side effects. A DI framework: too
much for six services. It would also add a dependency.

**Consequences.**

- (+) `GameController`, `Scorekeeper`, `OnlineRound` and `Matchmaker` are testable with `TestServices`.
- (+) A model's initializer shows which services it uses.
- (−) A new service needs an entry in `AppServices` and, for views, in `.services(_:)`.

## ADR-12: Online count through CloudKit

Status: accepted, 2026-12-16

**Context.** Random opponents are rarely found (R4). Before a search a player cannot tell whether anybody
else is online. An app cannot learn from Game Center who is signed in. A server of its own is ruled out
(ADR-1).

**Decision.** Every open app keeps an anonymous `Presence` entry in the public CloudKit database of the
app: random ID, time, protocol version, whether it searches. Renewed every 30 s, deleted on leaving. The
multiplayer page counts entries of the same protocol version from the last 90 s (section 3.2).

**Alternatives.** Game Center's query of current searches: shows no one who is only online. The own
search counted as well. Replaced the same day. A server of its own: contradicts ADR-1. No count: players
keep searching without knowing whether anybody is there.

**Consequences.**

- (+) Apple runs the database. Nothing to operate.
- (+) The count follows a search within seconds.
- (−) Privacy label "Data Not Linked to You": product interaction (Q14, section 8.11).
- (−) Devices without an iCloud account are not counted. An app that crashed counts for up to 90 s more.
- (−) The schema is set up once in the CloudKit Console (section 7.1).
