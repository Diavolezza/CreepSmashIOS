# 7 Deployment view

## 7.1 Infrastructure level 1

CreepSmash has no infrastructure of its own. Everything runs on the players' devices or at Apple and
GitHub.

```mermaid
flowchart TB
    subgraph dev["Developer's Mac"]
        xcode[Xcode, build.sh]
        sim[iOS simulators<br/>2 to 4 for network tests]
        tools[tools/: maps, sprites, sounds,<br/>energy scripts, App Store setup]
    end
    subgraph apple["Apple"]
        asc[App Store Connect]
        tf[TestFlight]
        store[App Store]
        gc[Game Center]
        ck[CloudKit]
    end
    subgraph gh["GitHub"]
        repo[Repository CreepSmashIOS<br/>code and docs]
        pages[Diavolezza.github.io<br/>support and privacy pages]
    end
    subgraph devices["Player devices"]
        iphone[iPhone, iOS 17 or later]
        ipad[iPad, iPadOS 17 or later]
        mac[Mac with Apple silicon<br/>iPad app]
    end

    xcode -- "tools/appstore/release.sh<br/>archive and upload" --> asc
    asc --> tf
    asc --> store
    tf -- "test builds with network log" --> iphone
    store --> iphone
    store --> ipad
    store --> mac
    xcode -- "git push" --> repo
    iphone <--> gc
    ipad <--> gc
    mac <--> gc
    iphone <--> ck
    ipad <--> ck
    mac <--> ck
    iphone <-. "Bonjour, same Wi-Fi<br/>or peer-to-peer" .-> ipad
```

| Element | Description |
|---|---|
| Developer's Mac | Builds, tests and releases. `./build.sh` runs the core tests and starts simulators. `tools/appstore/release.sh` archives the app and uploads it to App Store Connect. |
| App Store Connect | App metadata in English and German, Game Center leaderboards and achievements (set up by `tools/appstore/game_center.py`), review and release. |
| TestFlight | Test builds for friends and family. Only these builds can contain the network log (`NETLOG`). |
| App Store | The release builds for iPhone, iPad and Mac. |
| Game Center | Sign-in, matchmaking, message relay between devices, leaderboards and achievements. Apple runs it. |
| CloudKit | Public database for the online count. Apple runs it. The schema is set up once in the CloudKit Console ([instructions](../../appstore/cloudkit-presence.md)). |
| GitHub | The public repository with code and this documentation. The support page and the privacy policy lie in the repository `Diavolezza.github.io` (folder `creepsmash/`), the source files in `docs/appstore/web/`. |

### Mapping of building blocks to nodes

| Building block or artifact (section 5) | Node |
|---|---|
| CreepSmash app with `CreepSmashCore`, `CreepSmashMapArt`, `MapPreview`, `MapThumbnail` | Player devices, delivered by the App Store or TestFlight |
| Same app in Debug | iOS simulators and test devices on the developer's Mac |
| `CreepSmashCore` tests (`swift test`) | Developer's Mac |
| `tools/`, `build.sh` | Developer's Mac. Their output (assets, `BuiltInMaps.swift`) is part of the app. |
| Store texts, leaderboards, achievements | App Store Connect and Game Center. `tools/appstore/game_center.py` sets up leaderboards and achievements. |
| Support page and privacy policy | GitHub Pages, source in `docs/appstore/web/` |
| This documentation, `docs/SPEC.md`, `docs/energy.md` | GitHub repository |

## 7.2 Infrastructure level 2: one device

| Software | Packaging | Notes |
|---|---|---|
| CreepSmash app | `CreepSmash.app`, bundle ID `de.wanner-it.creepsmash` | App target, `CreepSmashCore` and `CreepSmashMapArt` linked statically. |
| MapPreview | Quick Look preview extension | Reads at most 64 KB of a `.creepmap` file. |
| MapThumbnail | Thumbnail extension | Draws the map picture as the file icon in the Files app. |
| Data in `UserDefaults` | App container | Records, settings, name, language, values already sent to Game Center. |
| Data in Application Support | App container | Saved game, own maps and maps from friends (`<id>.creepmap`). |
| Data in Caches | App container | Pictures of own maps in 960 and 480 px. The system may delete them, the app draws them again. |
| `Documents/netlog.txt` | App container, test builds only | Network log, at most 4 MB. Testers send it with "Send log" in the options. |

## 7.3 Build variants

| Variant | Built by | Differences |
|---|---|---|
| Debug | Xcode, `./build.sh` | `build.sh` sets `SWIFT_OPTIMIZATION_LEVEL=-O`, so that saved games replay quickly. |
| TestFlight | `release.sh`, optionally with `NETLOG=1` | With `NETLOG=1` the network log is compiled in. A `NETLOG` build is never submitted for App Store review. |
| App Store | `release.sh` | No network log. |
