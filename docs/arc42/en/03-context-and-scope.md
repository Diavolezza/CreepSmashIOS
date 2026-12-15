# 3 Context and scope

## 3.1 Business context

```mermaid
flowchart LR
    player([Player])
    friend([Other players])
    dev([Developer])

    cs[["CreepSmash app<br/>(on each device)"]]

    gc[Game Center]
    store[App Store and TestFlight]
    files[Files, AirDrop, Messages, Mail]
    pages[Support and privacy pages<br/>on GitHub Pages]

    player -- "taps, plays, invites" --> cs
    cs -- "boards, sound, results" --> player
    friend <-- "same game on their own device" --> cs
    cs <-- "sign-in, matchmaking, messages,<br/>leaderboards, achievements" --> gc
    store -- "app installation and updates" --> cs
    cs <-- "map files (.creepmap)" --> files
    cs -- "network log<br/>(test builds only)" --> dev
    dev -- "builds" --> store
    player -. "help, privacy policy" .-> pages
```

| Partner | Input to CreepSmash | Output of CreepSmash |
|---|---|---|
| Player | Taps on buttons and cells, name, map and opponents | Boards, sound, music, results, evaluation |
| Other players | Their commands, through their own CreepSmash app | The own commands |
| Game Center | Signed-in player, found opponents, messages of the others, achievement values | Match requests, messages, scores, achievements |
| App Store and TestFlight | The app and its updates | none |
| Files, AirDrop, Messages, Mail | Received map files | Shared map files; network log (test builds) |
| GitHub Pages | none | none. The App Store entry links to the support page and the privacy policy |

The original from 2008 had one more partner: its own game server. The remake has none (see ADR-1 in
section 9).

## 3.2 Technical context

```mermaid
flowchart LR
    subgraph device["Device A (iPhone, iPad or Mac)"]
        app[CreepSmash]
    end
    subgraph other["Device B, C, D"]
        app2[CreepSmash]
    end
    gc[(Game Center)]
    apple[(www.apple.com)]

    app <-- "GameKit: GKMatch, mode .reliable" --> gc
    gc <-- "GameKit" --> app2
    app <-- "TCP over Bonjour<br/>_creepsmash._tcp" --> app2
    app -- "HTTPS GET of a test page,<br/>only after a lost connection" --> apple
```

| Channel | Technology | Content |
|---|---|---|
| Online game | GameKit `GKMatch`, `sendData(..., dataMode: .reliable)` | `NetMessage` as JSON. Game Center delivers the messages completely and in order. Devices only meet devices with the same protocol version (`playerGroup`). |
| Game nearby | Network framework: `NWListener`, `NWBrowser`, `NWConnection` (TCP), Bonjour service `_creepsmash._tcp` | The same `NetMessage` as JSON, each with a 4-byte length in front. Messages larger than 1 MB drop the connection. |
| Discovery nearby | Bonjour service name and TXT record | `CS<protocol>-Q-<id>` (quick game), `CS<protocol>-C-<code>` (round with a code), `CS<protocol>-M-<code>-<player>` (host handover). TXT: host name, map, seats. |
| Online check | HTTPS GET of `www.apple.com/library/test/success.html` | Only in a Game Center round after the connection to the last opponent dropped (see section 6.4). |
| Map files | Uniform Type `de.wanner-it.creepsmash.map`, extension `.creepmap` | Text format, at most 64 KB are read. In a round the same text travels in `LobbyInfo` and `MatchSetup`. |
| Leaderboards and achievements | GameKit | Fastest wins per difficulty and number of opponents, 17 achievements. |

### Mapping of business partners to channels

| Business partner | Technical channels |
|---|---|
| Player | Touch, keyboard and pointer on the own device (no network channel) |
| Other players | Online game (through Game Center) or game nearby with discovery nearby |
| Game Center | Online game, leaderboards and achievements |
| Files, AirDrop, Messages, Mail | Map files, network log through the share sheet |
| App Store, TestFlight, GitHub Pages | none at runtime |
| www.apple.com | Online check. Not a business partner: only a technical aid after a lost connection. |

### Risks at the external interfaces

| Interface | Risk | Effect and handling |
|---|---|---|
| Game Center | Not available, or Apple changes GameKit | No online games. Games nearby and against the computer still work. See R1 and R4 in section 11. |
| Bonjour, local network | The player denies the permission for the local network. | Games nearby cannot find each other. The app shows where to allow it in the iOS settings. |
| www.apple.com | Apple removes or changes the test page. | The check fails. After a lost connection no device wins (ADR-8). The answer is checked for status 200, size and content. |
| Map files | A received file is too large, broken or hostile. | At most 64 KB are read. The app offers the map only if it passes all rules (section 8.3). |
| Other devices | A modified app sends invalid commands. | Every device rejects them the same way (Q15 in section 10). |
