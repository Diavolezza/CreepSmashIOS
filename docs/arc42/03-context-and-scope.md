# 3 Context and scope

> **arc42:** Delimits your system from all its communication partners (neighboring systems and users).
> It specifies the external interfaces. ([docs.arc42.org/section-3](https://docs.arc42.org/section-3/))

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
    icloud[iCloud key-value store]
    pages[Support and privacy pages<br/>on GitHub Pages]

    player -- "taps, plays, invites" --> cs
    cs -- "boards, sound, results" --> player
    friend <-- "same game on their own device" --> cs
    cs <-- "sign-in, matchmaking, messages,<br/>leaderboards, achievements" --> gc
    store -- "app installation and updates" --> cs
    cs <-- "map files (.creepmap)" --> files
    cs -. "own maps, not active yet" .-> icloud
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
| Files, AirDrop, Messages, Mail | Received map files (TestFlight builds) | Shared map files; network log (test builds) |
| iCloud key-value store | Own maps from other devices of the player | Own maps. Switched off until the iCloud capability is set up |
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
| Map files | Uniform Type `de.wanner-it.creepsmash.map`, extension `.creepmap` | Text format, at most 64 KB are read. |
| Leaderboards and achievements | GameKit | Fastest wins per difficulty and number of opponents, 17 achievements. |
