# 12 Glossary

> **arc42:** The most important domain and technical terms that your stakeholders use when discussing the
> system. ([docs.arc42.org/section-12](https://docs.arc42.org/section-12/))

## Game terms

| Term | Definition |
|---|---|
| Board | The area of one player: 16 × 16 cells of 20 pixels with the path of the map. Every player has a board with the same map. |
| Bounty | Credits a player gets when a tower on their board destroys a creep. |
| Computer opponent (bot) | A player computed by the app, in the levels easy, normal and hard. Called CPU1, CPU2 … in network games. |
| Creep | A unit that walks along the path. 16 types, from Mercury (50 credits) to Fat Colossus (1,000,000 credits). |
| Credits | The money of a player. Start: 500. |
| Defense rate | Share of the arriving creep health that the towers of a player destroyed. Part of the evaluation after a game. |
| Defense share | Credits a player put into towers, as a share of all credits the player earned. |
| Fast lane | A straight path section on which creeps move two to four times as fast. |
| Income | Credits paid to each player every 8 seconds. Every creep sent raises the sender's income for good. |
| Jump | Two path points far apart. Creeps fly across in the time of one cell. Drawn as two portals. |
| Lives | Each player starts with 20. A creep that reaches the end of the path costs one life. |
| Map | Path points and blocked cells. 14 built-in maps, plus own maps in TestFlight builds. |
| Ring | The order of players: 1 → 2 → 3 → 4 → 1. Creeps go to the next living player in the ring. |
| Send mode | Who receives a creep: the next player, all opponents, or a random opponent. Each player can switch it during the game. |
| Target strategy | How a tower picks its target: closest, farthest, fastest, strongest, weakest, optionally locked. |
| Tower | A building on a cell of the own board that shoots creeps. 6 types (Basic, Slow, Splash, Rocket, Speed, Ultimate) with up to 4 levels. |
| Utilization | Arriving creep health compared with the damage the installed towers could deal. Low utilization means overprovisioning. |
| Wave | Several creeps of one type sent one after another. A player sends creeps while holding the button. Computers send waves of up to 20. |

## Technical terms

| Term | Definition |
|---|---|
| Bonjour | Apple's protocol for finding services in the local network. Used for games nearby. |
| Bundle (`NetBundle`) | The message a device sends every tick: its commands up to tick T, optional checksums, ping and pongs. |
| Checksum | A 64-bit FNV-1a hash of the game state. Compared every 20 ticks. |
| Command | An action of a player: build, upgrade, sell, change strategy, send creep, change send mode, surrender. |
| Determinism | The property that the same setup and the same commands give the same game on every device. |
| Game Center | Apple's game service: sign-in, matchmaking, messages, leaderboards and achievements. |
| `GKMatch` | The GameKit object that connects the devices of an online round. |
| Guest | A device in a round that is not the host. It is connected only to the host. |
| Handover | Transfer of the host role to another device when the host is gone (ADR-7). |
| Host | The device that opens a round. It forwards the guests' bundles and settles pause and surrender. Player 0 at the start. |
| Input delay | Number of ticks between a tap and the tick in which the command takes effect. 4 to 8 ticks. |
| Lobby | The waiting room before a network game: seats for people and computers. |
| Lockstep | Network method in which all devices compute the same game and exchange only commands (ADR-2). |
| `Match` | The protocol in the core for a running game. `LocalMatch` against the computer, `NetworkMatch` over the network. |
| `MeshLink` | Turns a Game Center match into point-to-point connections (`Transport`). |
| NetLog | Network log of test builds in `Documents/netlog.txt`. |
| Party code | A code of Game Center activities (iOS 26) that friends enter to join a round. |
| Postel's law | "Be conservative in what you send, be liberal in what you accept." In CreepSmash: check every value from outside, never crash on it (section 8.2). |
| Protocol version | `NetMessage.protocolVersion`. Raised with every incompatible change. Only devices with the same version play together. |
| Round trip | Time for a ping to another device and its answer. Basis of the input delay. |
| Simulation version | `NetMessage.simulationVersion`. Raised with every change to rules or simulation. Saved games of another version are dropped. |
| Tick | One step of the simulation, 50 ms. 20 ticks per second. |
| `Transport` | The interface for a connection to another device: complete, in order, without loss. |
