# 12 Glossary

Terms with a specific meaning in this documentation, with the term used in the German version.

| Term | German | Definition |
|---|---|---|
| Board | Spielfeld | The area of one player: 16 × 16 cells of 20 pixels with the path of the map. Every player has a board with the same map. |
| Bundle (`NetBundle`) | Bündel | The message a device sends every tick: its commands up to tick T, optional checksums, ping and pongs. |
| Checksum | Prüfsumme | A 64-bit FNV-1a hash of the game state. Compared every 20 ticks. |
| Command | Befehl | An action of a player: build, upgrade, sell, change strategy, send creep, change send mode, surrender. |
| Computer opponent (bot) | Computergegner | A player computed by the app, in the levels easy, normal and hard. Called CPU1, CPU2 … in network games. |
| Creep | Creep | A unit that walks along the path. 16 types, from Mercury (50 credits) to Fat Colossus (1,000,000 credits). |
| Defense rate | Abwehrquote | Share of the arriving creep health that the towers of a player destroyed. Part of the evaluation after a game. |
| Defense share | Abwehranteil | Credits a player put into towers, as a share of all credits the player earned. |
| Determinism | Determinismus | The property that the same setup and the same commands give the same game on every device. |
| Draw | Unentschieden | The last players go out in the same tick. Nobody wins. |
| Guest | Gast | A device in a round that is not the host. It is connected only to the host. |
| Handover | Host-Übergabe | Transfer of the host role to another device when the host is gone (ADR-7). |
| Host | Host | The device that opens a round. It forwards the guests' bundles and settles pause and surrender. Player 0 at the start. |
| Income | Einkommen | Credits paid to each player every 8 seconds. Every creep sent raises the sender's income for good. |
| Input delay | Eingabeverzögerung | Number of ticks between a tap and the tick in which the command takes effect. 4 to 8 ticks. |
| Lobby | Warteraum | The waiting room before a network game: seats for people and computers. |
| Lockstep | Lockstep | Network method in which all devices compute the same game and exchange only commands (ADR-2). |
| Map | Karte | Path points and blocked cells. 14 built-in maps plus own maps. |
| `Match` | `Match` | The protocol in the core for a running game. `LocalMatch` against the computer, `NetworkMatch` over the network. |
| Online count | Online-Anzeige | Line on the multiplayer page: how many other apps of the same version are open, how many of them search. From CloudKit (ADR-12). |
| Party code | Party-Code | A code of Game Center activities (iOS 26) that friends enter to join a round; the app makes it as 3+3 characters, e.g. 7HQ-X2M. It is shown and typed without the dash (7HQX2M); the app adds it for Game Center. |
| Postel's law | Postels Gesetz | "Be conservative in what you send, be liberal in what you accept." In CreepSmash: check every value from outside, never crash on it (section 8.3). |
| Protocol version | Protokollversion | `NetMessage.protocolVersion`. Raised with every incompatible change. Only devices with the same version play together. |
| Ring | Ring | The order of players: 1 → 2 → 3 → 4 → 1. Creeps go to the next living player in the ring. |
| Round trip | Rundlauf | Time for a ping to another device and its answer. Basis of the input delay. |
| Send mode | Sendemodus | Who receives a creep: the next player, all opponents, or a random opponent. Each player can switch it during the game. |
| Simulation version | Simulationsversion | `NetMessage.simulationVersion`. Raised with every change to rules or simulation. Saved games of another version are dropped. |
| Target strategy | Zielstrategie | How a tower picks its target: closest, farthest, fastest, strongest, weakest, optionally locked. |
| Tick | Tick | One step of the simulation, 50 ms. 20 ticks per second. |
| Tower | Turm | A building on a cell of the own board that shoots creeps. 6 types (Basic, Slow, Splash, Rocket, Speed, Ultimate) with up to 4 levels. |
| `Transport` | `Transport` | The interface for a connection to another device: complete, in order, without loss. |
| Utilization | Auslastung | Arriving creep health compared with the damage the installed towers could deal. Low utilization means overprovisioning. |
