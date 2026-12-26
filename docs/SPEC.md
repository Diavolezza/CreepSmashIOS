# CreepSmash iOS – Game Rules and Values

Source: the Java original (github.com/khakulov/CreepSmash), written in the course *Informatikprojekt 2* at HFT Stuttgart.
This document records what the Swift remake takes over and where it deliberately deviates.

## 1 Game principle

- 2 to 4 players, each with an own board showing the same map (the app: 2 to 4 over the network – people and computers mixed – and up to 4 against the computer).
- Start: 20 lives, 500 credits (original: 200 – the opening was too slow), 200 credits income.
- Every 8 seconds the income is added to the credits (original: 15 seconds; changed so that a game between equal opponents takes about 11 instead of 19 minutes; app 1.0.11 to 1.1.3: 10 seconds, about 13–14 minutes).
- Credits buy towers on your own board (defense) or send creeps to the next player's board (attack).
- Every creep you send raises your income permanently.
- A creep that reaches the end of the path costs the board owner one life and then continues on the board of the next living player – never on the sender's board. With 2 players it simply starts again on the opponent's board.
- A creep that is shot down pays its bounty to the board owner.
- A player with 0 lives is out; their towers stop shooting, creeps on their board move on to the next player. The last survivor wins.
- Player order (ring): player 1 → 2 → 3 → 4 → 1. In the original: top left → top right → bottom right → bottom left.

## 2 Timing

| Value | Original | Remake |
|---|---|---|
| Tick | 50 ms (20 ticks/s) | same |
| Income interval | 300 ticks = 15 s | 160 ticks = 8 s (up to app 1.0.10: 300, up to 1.1.3: 200) |
| Lead time before the game starts | 300 ticks (loading + countdown) | 100 ticks (5 s countdown), configurable |
| First income | at game start | same |
| Action until effect (build, upgrade, sell, strategy) | about 50 ticks (server delay during which the tower is "under construction" and does not shoot) | input delay (4 ticks) + 40 ticks build time, configurable |

## 3 Board and map

- 16 × 16 cells of 20 pixels → 320 × 320 pixels per player.
- Map file (text): a line with the image file (`.jpg`/`.png`), path points `x,y` (in walking order), blocked cells `x;y`; lines starting with `#` are comments.
- Path cells and blocked cells cannot be built on; each cell holds at most one tower.
- Maps: 14 own designs, generated with `tools/maps/generate.py` and embedded with `tools/maps/embed.py`. The original map BLUE (75 path points) is only used by the tests (`Tests/.../OriginalBlueMap.swift`).
  - Plain paths: Blue, Neon, Spiral, Canyon, Circuit, Volcano.
  - With the special sections that several original maps have (raceways, speedrace, jumping creeps, richtungswechsel …): Raceway (three laps with fast straights), Wormhole (two jumps through portals), Aurora (three dead ends the creeps walk into and back), Crossroads (the path crosses itself three times), Maelstrom (spiral inwards, then a 4× fast lane straight out across the rings), Pendulum (two corridors, each walked out at normal speed and back at 2× and 3×), Asteroids (diagonal zigzag), Rapids (meanders with 2× and 3× rapids).
- Every path segment takes the same time, however long it is (as in the original). This gives the special sections:
  - Fast lane: path points k cells apart on a straight line – creeps are k times as fast there. The skipped cells belong to the path (not buildable). Drawn with yellow chevrons, one per multiple of the speed.
  - Jump: two path points far apart off a straight line – creeps fly across in the time of one cell; the cells below stay buildable. Drawn as two portals with a dotted line.
  - Laps, crossings and dead ends: path points visited more than once – towers there get the creeps several times.
  - Diagonal steps (|dx| = |dy| = 1).
- The map selection names the tempo of each map.
- Own maps (since version 1.2 in every build, switch `Features.customMaps`; `CustomMap`): the map file above plus metadata lines that older parsers read as comments – `#!creepsmash-map 1` (format version, required; a higher version is refused with "newer app needed"), `#!name …`, `#!world meadow|space|ocean|volcano|polar|circuit` (unknown → meadow) and `#!deco OBSTACLE x;y`. Each world has its own ground, track and four obstacles in slots 1–4: meadow tree, bush, rock, pond; space asteroid, satellite, planet, wreck; ocean reef, coral, buoy, shipwreck; volcano lavapool, crater, rock, smokestack; polar iceberg, igloo, snowpile, penguin; circuit chip, capacitor, resistor, solderpad. An obstacle cell is a blocked cell with a look (the canonical text also lists it as `x;y`); an obstacle of another world or an unknown one becomes slot 1, plain blocked cells look like slot 1; switching the world keeps the slots. Unknown lines are ignored, wrong values in known lines refuse the map. The id is `u:` plus the first 16 hex characters of SHA-256 over the canonical text (fixed line order, cells sorted by row and column, name in Unicode NFC). Rules (each reported with actual value and limit): text ≤ 8 KB, coordinates 0…15, path starts on the edge, path length 20…120 cells (the cells as seen: a fast lane counts every cell it runs over, a jump only the cell it lands on, laps count each time; every length shown for own maps is this one; Rennbahn, the longest built-in map, has 105), every step one cell straight or diagonal, a straight fast lane of 2…4 or a jump, at most 4 jumps, at most 40 blocked and obstacle cells and none on the path, at least 40 free cells within 50 px of a path point (the computer's cell measure), name 1…24 characters without line breaks. All 14 built-in maps pass.
- Own maps, drawing and storage: `MapRenderer` draws ground, track (rim, fast-lane chevrons, jump portals; start arrow and chequered finish only in the editor; an end on the edge runs out over that edge, straight on if the last step leads out, never on past the last cell) and obstacles of the world in the look of `generate.py`, seeded from the map id; the app draws each map once in 960 and 480 px and keeps the pictures in Caches (`CustomMapImages`, key: id and `MapRenderer.version`). `CustomMapStore` keeps own maps and maps from friends as `<id>.creepmap` in Application Support and checks every file on reading (broken files are skipped and logged; from friends only valid maps, own maps may be drafts). Own maps can be mirrored through the iCloud key-value store (`map.<id>`, deletion marks `del.<id>`), switched off until the iCloud capability is set up (`Features.customMapCloudSync`).
- Map workshop: a fourth corner button on the start screen opens the own maps and the maps from friends (new map, copy of a built-in, own or friend's map, edit, test game, share, delete). The editor (`MapEditor` in the core) has the tools path (start on the edge, drag from cell to cell, gaps on a line filled; a finger cutting a corner gives a normal corner through the neighbouring cell (straight on first), a diagonal step only when the stroke runs at about 45° over its last cell and the one before, back onto the previous point removes a step, crossing the own path only straight on), fast lane (tap a straight run, factor ×1…×4; the eraser on a fast lane first makes it normal), jump (tap a free cell off the line from the path end, at most 4), obstacle (the four of the world) and eraser (obstacle away, or path cut off there), undo/redo per gesture, the world switch, a "tower value" overlay (the computer's cell measure), the rules as a traffic light and length and tempo (`MapTempo`, updated when the finger lifts). A test game is one game against one computer (Normal) on a saved, valid map; played to the end (won or lost) it marks the map as played (`played.txt`, keyed by `CustomMap.gameplayID`: path and blocked cells only), so renaming or another world keeps the mark, while moving a path point or a blocked cell needs a new test game before sharing. Games on own maps never count for records, leaderboards or achievements; a saved game on an own map keeps the map text and can be continued even after the map is deleted. Own maps and maps from friends are listed alphabetically. Saving in the editor returns to the list, scrolled to the saved map. The map choice against the computer shows one row: built-in maps, then own maps, then maps from friends, each group under a small title (empty groups left out); every map card shows its name and tempo; no feature tags (jumps, fast lanes …) anywhere, the picture shows them. Rounds for several devices with a code or an invitation offer the same maps (see Network); the quick game stays on built-in maps.
- Sharing maps: a map with a finished test game is shared as a file `<name>.creepmap` (the canonical text; the name without characters file systems refuse) through the system share sheet, from the workshop or the end of the test game. The file type `de.wanner-it.creepsmash.map` (conforms to public.data and public.content) and the app as its viewer are declared in every build; where the switch is off an opened file is ignored without a message. A received file (AirDrop, Messages, Mail, Files) goes to the window that is open; at most 64 KB are read, UTF-8 (also with a byte order mark) or UTF-16 with a byte order mark, and only a map that passes every rule is offered ("Map received": picture, name, length, world, tempo; take over or refuse). Taken over, it is stored under "From friends"; a map with the same id in either list is reported as there already; anything else gets a short message. While a game runs, the message waits until the game is left. Two app extensions show map files outside the app, in every build: `MapPreview` (Quick Look: the picture without start and finish, name, world and length; a file that cannot be read gives "Not a valid CreepSmash map"; also how to take the map over) and `MapThumbnail` (the picture as the file icon in Files; unreadable files keep the system icon). Both read at most 64 KB and also show drafts. `MapRenderer` draws one picture at a time, because Core Graphics gives different pixels when several contexts draw in parallel (the system asks for thumbnails in parallel).

## 4 Creeps

Movement: a path segment (from point i to point i+1) has 1000 steps. Each tick a creep advances by `speed` steps. A creep with speed 70 therefore needs a little over 14 ticks (0.7 s) per cell.

| # | Name | Price | Income | Health | Speed | Bounty | Special |
|---|---|---:|---:|---:|---:|---:|---|
| 1 | Mercury | 50 | 5 | 300 | 70 | 5 | |
| 2 | Mako | 100 | 10 | 700 | 65 | 10 | |
| 3 | Fast Nova | 250 | 25 | 1,400 | 80 | 25 | |
| 4 | Large Manta | 500 | 50 | 3,500 | 50 | 50 | |
| 5 | Demeter | 1,000 | 90 | 7,000 | 60 | 90 | |
| 6 | Ray | 2,000 | 180 | 14,000 | 65 | 180 | immune to slowing |
| 7 | Speedy Raider | 4,000 | 360 | 30,000 | 90 | 360 | fast |
| 8 | Big Toucan | 8,000 | 720 | 80,000 | 60 | 720 | |
| 9 | Vulture | 15,000 | 1,200 | 140,000 | 70 | 1,200 | |
| 10 | Shark | 25,000 | 2,000 | 250,000 | 75 | 2,000 | immune to slowing |
| 11 | Racing Mamba | 40,000 | 3,200 | 500,000 | 100 | 3,200 | fast |
| 12 | Huge Titan | 60,000 | 4,800 | 1,200,000 | 65 | 4,800 | |
| 13 | Zeus | 100,000 | 7,000 | 1,500,000 | 65 | 7,000 | regenerates 500 health per tick |
| 14 | Phoenix | 200,000 | 14,000 | 2,500,000 | 80 | 14,000 | immune to slowing |
| 15 | Express Raptor | 400,000 | 28,000 | 6,000,000 | 140 | 28,000 | very fast |
| 16 | Fat Colossus | 1,000,000 | 56,000 | 15,000,000 | 70 | 56,000 | |

Income = 10 % (creeps 1–4), 9 % (5–8), 8 % (9–12), 7 % (13–16) of the price.

Wave: a tap sends one creep. In the original a long press sent a wave of up to 20 creeps of the same type (as many as the credits allow), 130 ms apart. The remake sends one creep after the other (every 120 ms) for as long as the button is held, until the credits run out; the credits count down with each creep. (The computer opponent still uses the wave command, up to 20 creeps 3 ticks apart.)

## 5 Towers

Columns: price (of the level; an upgrade costs the price of the next level), range (pixels), reload time (ticks between two shots), damage per shot, splash radius (pixels), splash falloff at the edge, slowing (fraction), slowing duration (ticks).

| Tower | Level | Price | Range | Reload | Damage | Splash | Falloff | Slow | Slow ticks | Weapon |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---|
| Basic | 1 | 50 | 35 | 13 | 25 | – | – | – | – | laser |
| | 2 | 100 | 40 | 13 | 50 | – | – | – | – | laser |
| | 3 | 750 | 45 | 13 | 200 | – | – | – | – | laser |
| | 4 | 2,000 | 50 | 13 | 750 | – | – | – | – | laser |
| Slow | 1 | 100 | 35 | 15 | 25 | – | – | 30 % | 40 | slow laser |
| | 2 | 200 | 45 | 16 | 50 | – | – | 35 % | 40 | slow laser |
| | 3 | 400 | 50 | 17 | 75 | – | – | 45 % | 50 | slow laser |
| | 4 | 3,000 | 55 | 18 | 100 | 25 | 0.7 | 50 % | 50 | slow splash |
| Splash | 1 | 250 | 40 | 15 | 50 | 35 | 0.7 | – | – | splash laser |
| | 2 | 750 | 45 | 12 | 200 | 35 | 0.7 | – | – | splash laser |
| | 3 | 3,000 | 55 | 10 | 400 | 35 | 0.6 | – | – | splash laser |
| | 4 | 7,500 | 60 | 10 | 1,100 | 35 | 0.5 | – | – | splash laser |
| Rocket | 1 | 1,000 | 50 | 75 | 1,000 | 25 | 0.8 | – | – | rocket |
| | 2 | 3,000 | 60 | 75 | 2,500 | 25 | 0.8 | – | – | rocket |
| | 3 | 7,500 | 70 | 65 | 7,500 | 30 | 0.7 | – | – | rocket |
| | 4 | 15,000 | 80 | 60 | 15,000 | 35 | 0.6 | – | – | rocket |
| Speed | 1 | 1,000 | 50 | 9 | 225 | – | – | – | – | laser |
| | 2 | 3,000 | 55 | 7 | 450 | – | – | – | – | laser |
| | 3 | 7,500 | 60 | 5 | 1,100 | – | – | – | – | laser |
| | 4 | 15,000 | 65 | 3 | 1,800 | – | – | – | – | laser |
| Ultimate | 1 | 20,000 | 100 | 100 | 25,000 | – | – | – | – | laser |
| | 2 | 50,000 | 150 | 50 | 40,000 | – | – | – | – | laser |

- Selling returns 75 % of all level prices paid.
- Range: distance between the cell centers of tower and creep < range.
- A tower fires as soon as its reload time has passed and its target strategy finds a creep in range; then the reload time starts again.

### Weapons

- **Laser:** full damage to the target immediately.
- **Slow laser:** like the laser; afterwards the target (unless immune) is slowed to `base speed × (1 − slow)` for the slowing duration, but only if that makes it slower than it is now.
- **Splash laser:** hits all active creeps within the splash radius around the target. Damage per creep = `damage − damage × falloff × distance / splash radius`.
- **Slow splash:** splash laser plus slowing of all creeps hit.
- **Rocket:** flies to the target and accelerates on the way (0.075 px per tick, +0.03 px each tick). If the target dies first, the rocket picks a new target by its strategy, otherwise it fizzles. On impact it deals splash damage as above.

### Target strategies

| Strategy | Choice among the creeps in range | Default for |
|---|---|---|
| Closest | smallest distance to the tower | Basic, Splash |
| Farthest | furthest along the path | – |
| Fastest | highest current speed, non-immune preferred | Slow |
| Strongest | most health | – |
| Weakest | least health | Rocket, Speed, Ultimate |

"Locked": the tower keeps its last target as long as it lives and stays in range.
On a tie the creep checked last wins (order: order of entry on the board).

Finding in the original code: for Fastest, Strongest and Weakest the comparison is reversed. "Strongest" actually picks the creep with the least health, "Weakest" the one with the most, "Fastest" the slowest. The remake implements the strategies as named. So that Rocket, Speed and Ultimate behave as players are used to, their default is "Weakest" (in the original it was called "Strongest" but acted as "Weakest").

## 6 Network (lockstep)

Original: the server assigns each action an execution round (`current round + 50`) and sends it to all clients; every client runs the same simulation. The server also sets the pace (the highest round clients may compute).

Remake without a server (`CreepSmashCore/Sources/CreepSmashCore/Network.swift`):

- Every device runs the complete simulation of all boards.
- Inputs get an execution tick (`current tick + input delay`) and are sent to the other devices.
- Star: every guest is connected only to the host (player 0). The host forwards each guest's packets to the other guests and decides what must be decided once (who is out, whose pause counts).
- Each person sends one packet per tick, even if it is empty. A device computes a tick only once the packets for that tick of all people still in the game have arrived; otherwise it waits ("Waiting for …"). Nobody waits for a player who is out.
- Computer players are computed on every device alike (seed from the host), so they cause no network traffic.
- Every 20 ticks the guests send a checksum of the game state to the host and the host sends its own to the guests. If they differ, the game has diverged (a bug; the host tells everyone, the game stops).
- Credits and income of all players are part of the shared state. An action is checked when it executes (enough credits, cell free, tower ready); if it is invalid it is dropped the same way on every device. This replaces the anti-cheat part of the old server.
- Versions: the app version is 0.M.P (build B). M changes with every incompatible change and follows the protocol version (M = `NetMessage.protocolVersion` − 3; protocol 5 = 0.2), so devices with the same minor version always play together and continue each other's saved games. P counts the commits within a minor version (from 0; the first commit is tagged v0.M.0). B counts all commits. `./build.sh commit` sets them.
- Lobby: the host (player 0) picks the map and opens a round with four seats. Guests take the free seats in the order they arrive (the host checks the protocol version, `NetMessage.protocolVersion`, to be raised with every incompatible change to rules, simulation or messages); the host can give free seats to computers (easy, normal, hard) and starts with at least two taken seats. The taken seats become players 0, 1, … in their order; computers are named CPU1, CPU2, … The quick game is a lobby with two seats that starts by itself. Own maps (since protocol 9, version 1.2) travel with the round: in a round with a code, an invitation or a Game Center code the host may pick an own map or one from friends; its canonical text goes along in the lobby message (`LobbyInfo.mapText`) and in the start (`MatchSetup.mapText`, also in a rematch). Every guest checks it like an imported file (`MatchMap.resolve`: at most 64 KB, every rule, the text has to give exactly the announced `u:` id) and leaves with a clear reason otherwise (`invalidMap`: "The map of this round breaks a rule", `mapMismatch`: "… was changed on the way"); nothing else of the lockstep changes. A received map that is not stored yet is kept under "From friends" without a question, so it can be played again. Quick games and random opponents stay on built-in maps.
- Codes (since 1.2.14): a round nearby gets 4 characters from `ABCDEFGHJKLMNPQRSTUVWXYZ23456789` (no 0/O, 1/I); 5 characters, as made by 1.2.13 and earlier, are still accepted. A Game Center code is made by the app as two parts of 3 characters from Game Center's own alphabet (`GKGameActivity.validPartyCodeAlphabet`: 2–9, C F G H J M P Q R V W X), e.g. `7HQ-X2M`; if Game Center does not take it, its own longer code is used. Since 1.2.35 the code is shown, shared and typed without the dash (`7HQX2M`, `GameCenter.displayPartyCode`); typing is case-insensitive, a typed or pasted dash is dropped, and `GameCenter.partyCode(fromInput:)` puts it back in the middle for Game Center, also for its longer codes.
- Discovery: a device advertises the Bonjour service `CS<protocol version>-Q-<random id>` (quick game) or `CS<protocol version>-C-<code>` (round with a code; host name, map and taken/total seats in the TXT record, so the multiplayer page lists the open rounds nearby) and only connects to services with its own version. Services of another version are recognized by the same scheme and never connected to; the search then says whether the other device has a newer or an older version (quick game: a notice, the search goes on; code game: the search stops with a message); no request to update, since a newer version may not be in the App Store yet.
- Pause applies to all devices (also when an app goes to the background; online only then, not when it is merely inactive – a notification or a Game Center banner must not stop the others). Only the player who paused can go on; then a 3-second countdown runs on all devices before the game continues. The others see how long the pause has lasted. If it lasts longer than 1 minute, the player who paused is out (the host decides and sends `pauseExpired`; the host's own surrender goes into its packets, a guest's surrender the host puts into its packets); the others go on after the countdown, with two players the waiting one wins. The paused device learns it as soon as it runs again – also when the connection has dropped meanwhile. If two pause at the same moment, the pause the host received first counts (the host's own pause before a guest's). Pausing again during the own countdown keeps the time already paused. Players who are out cannot pause.
- Leaving the game counts as surrender: a guest who leaves surrenders in the host's next packet (message `dropped` to the others), the others go on. If only computers are left besides a guest when the host has left, the guest plays on alone. Losing the connection counts the same while other people still play (they confirm the game goes on).
- Lost connection to the last opponent (no goodbye: network gone, app stopped): both sides would count the other one's surrender, so the game stands still (`connectionLost`). In a Game Center round the app then checks whether the own device is online: no network outage and no time in the background within the last 60 s, and a request to Apple (`www.apple.com/library/test/success.html`, answer checked) succeeds. If so, the others are out and the game goes on here (`opponentsGone()`: they surrender, with two players this device wins); otherwise the round ends without a winner. So whoever stops the app or loses the network does not win, the one who stays does. A nearby round ends without a winner (both devices are usually online, the check would not tell who is to blame). Exception, in every kind of round: the connection drops during the opponent's pause (their app went to the background, where iOS soon closes the connections; up to about 30 s the app keeps them with a background task). Then the opponent left: the game goes on here at once, the one who went away gets no result.
- Game Center: the players must be connected within 30 s, otherwise the attempt ends with a message. On leaving, the app disconnects from Game Center only 2 s later, so the surrender still goes out.
- Random opponents (Game Center): the search lasts 30 s from the tap on "Find opponents"; the dialog counts the seconds down. Game Center itself never gives up while nobody else searches, so after 30 s the search stops. With at least one person found, the round starts with them plus computers (Normal) on the free seats; once a person is found, the lobby says how many and keeps the same end (at least 5 s). An online round never starts with computers only: with nobody found the dialog says "Nobody found" and offers "Keep searching" (another 30 s), "Play against computers" (the usual setup on this device) and "Cancel". Online games without another person would not count as multiplayer games anyway (`GameSummary.humanOpponents` 0). The card under "Random opponents" shows how many others searched within about the last minute (`queryPlayerGroupActivity`); this device's own requests of the last 90 s are taken off, since Game Center counts each of them.
- Handover: if the host is gone (left, crashed, connection lost) while other people still play, the game stops on all devices ("… is gone – the connection is being rebuilt"). The person with the lowest player number still in the round takes over: it advertises `CS<v>-M-<code>-<player>`, the others connect to it (a candidate that cannot be reached within 6 s is skipped). Every device keeps the packets of the last 200 ticks and sends them along with its next tick (`resync`); the new host puts them together and sends back the packets each device may be missing plus, for every person who did not come along, the tick in which this person surrenders: after the last tick of which any device has a packet, and not before a tick any device has already computed (`resume`). Then all devices go on from the same state after a 3-second countdown. A device that finds nobody (the new host waits 12 s) ends the round for itself – so a device that alone lost the connection does not win by it. A quick game has no code and no handover (with two people none is needed). A player who is out and watches and falls out of step only leaves itself; the game is not affected.
- Transports: TCP via Bonjour (`_creepsmash._tcp`, same network or peer-to-peer between nearby devices); Game Center will follow. For a round with a code the host advertises a service whose name contains the code and accepts several guests; for the quick game every device advertises and browses at the same time, and the device with the smaller random id connects to the other. The connecting device first tries for 2 s only through the shared network (1 s in a handover); if that does not get through, the direct way between the devices is allowed too. The way is chosen once per connection and never changed during a game.
- Update note: online only the same version plays together. An app from the App Store asks Apple's public lookup (`itunes.apple.com/lookup`, bundle id and region, nothing about the player) at most once a day. If the store has a newer major or minor version, the menu shows a note once per version ("Update now" opens the store page, "Later"). Never during a game, never forced; not in debug builds and not from TestFlight. Any answer that does not fit is ignored.

## 7 Deliberate deviations from the original

1. Integer arithmetic instead of `double` (positions in milli-pixels, integer square root), so all devices compute bit-identically. Angles and rendering are computed in the UI only.
2. Credits are not deducted locally right away but when the command executes in the shared state. Until then the UI shows the reserved costs.
3. Countdown 5 s instead of 15 s.
4. Layout: landscape, both boards the same size side by side. iPhone: towers on the left, creeps on the right. iPad: the boards use the full width, towers below the own board, creeps below the opponent's board.
5. Target strategies work as named (see section 5).
6. Start credits 500 instead of 200.
7. Send modes "next", "all" and "random" (the original's game modes 0–2) can be switched by each player during the game instead of being fixed for the whole game. "All" sends the creep to every living opponent; price, income bonus and health count once per recipient. "Random" draws the recipient from the game state, so every device draws the same.
8. Layouts with more than two players: iPhone – the next opponent's board large, a chip per opponent above it (a tap shows that board); iPad landscape – the own board and the shown opponent's board (the next one in the ring unless another was tapped) side by side and the same size, the towers below the own board, the other opponents small below the opponent's board with the send mode next to them, the creeps in one row of fixed height across the bottom; iPad portrait – the opponents small at the top, the creeps below them, the own board at the bottom. The board that receives the own creeps is framed in gold.
9. Statistics per player: damage done by the towers and health of all creeps sent (for the evaluation after the game).
   The evaluation also rates the defense with three Green IT terms, each compared with the opponents: was the service
   delivered ("defense rate": share of the arriving health shot away; just below 100 % it shows one decimal), how much
   capacity stood idle ("utilization": arriving health in relation to the installed capacity – the damage all towers
   could deal if creeps always passed them – summed up while the player is in the game), and how much of the income
   went into the defense ("defense share": credits put into towers – building and upgrades minus refunds – of all
   credits earned, start credits included). Credits per health shot away are not shown: they depend on how much the
   opponents send and on the own income, and an overrun defense looks cheap. A chart shows per income round the
   installed capacity and the arriving health; the gap between them is overprovisioning, red dots mark the rounds
   with lives lost (capacity too small for the peak), and touching a round shows its utilization. Towers standing
   ready for at least 2 minutes while their player is in the game and busy less than 5 % of that time are mentioned
   below the chart as zombie towers (rare, because the path leads past all towers). Achievements: "Efficient" (a win
   with a defense rate of at least 90 % and a utilization of at least 40 %), "Lean" (a win with a smaller defense
   share than every opponent).
   The leaderboard keeps the fastest wins per difficulty and number of computer opponents (1, 2 or 3).
10. Graphics: towers and creeps are own designs (`tools/sprites/sprites.py`), line drawings rendered large and scaled down smoothly. Colors mean the same as in the original: a tower's level is green, yellow, red, white; creeps cycle green, gray, yellow, red in each group of four, and white creeps (Ray, Shark, Phoenix) cannot be slowed down. A tower turns its barrel towards the creep it shoots at (display only, not part of the game state).
11. Sound effects are synthesized (`tools/sounds/sfx.py`), not the original recordings; same events, same file names.
12. A tower does not fire while it is being built or upgraded (in the original it fired during the upgrade). It still fires while it is sold or changes its target strategy.
13. Computer opponents have playing styles (favorite tower line, where along the path they build, how much they invest in attacks, a single strong creep or a few medium ones, decision rhythm), drawn anew for every game, so several computers do not play alike. Tests use the neutral style. A computer chooses the wave that gets the most creeps through the opponent's defense (played through in a copy of the opponent's board); on a tie the wave with the most health, so it builds pressure instead of sending masses of weak creeps that a splash tower shoots down at once. A computer sizes its defense by the income of the player whose creeps arrive on its board (the previous one in the ring; the strongest other player counts half, since creeps that get through walk on). "Hard" risks lives early: in the first three minutes, as long as it has lost at most five lives, it builds only against creeps already on its board, so its income grows sooner. With more than two players it sends double waves: it holds the money for one income round, sends it just before the payment and the new income right after it, so both waves arrive together. Against a victim with little defense (towers worth less than two and a half of its income rounds, from the second minute on) "hard" sends every credit at once: no saving, no double wave, and losing lives cuts its attack only below nine lives. "Hard" also builds nearer the exit and otherwise saves for big waves: it sends one when it gets creeps through (and waiting would not get clearly more through per credit) or when two income rounds are saved; while saving, two fifths of the fresh money still go out at once as a few strong creeps, so the income keeps growing. Since protocol 9 (version 1.2) online games play with the same computers as games on one device.
14. In a game against computers the game stops for the player who is out (the remaining computers are not played on in the background); the result shows the player's place.
15. A game against the computer can be interrupted and continued later, even after the app has been closed (`SavedGame`, `CreepSmash/SavedGameStore.swift`). It is saved at every pause (also when the app goes to the background), every 30 seconds and with "Continue later" in the pause menu. Only the setup and the player's inputs are stored; continuing replays them, and since the simulation is deterministic the computers decide exactly as before. A saved game of another simulation version (`NetMessage.simulationVersion`) is dropped. Starting a new game against the computer replaces the saved one; an abandoned saved game does not count as a loss. The core package is compiled optimized in Debug builds too, so the replay takes only a moment.
