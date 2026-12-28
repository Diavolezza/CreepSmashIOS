# 11 Risks and technical debt

## 11.1 Risks

| No. | Risk | Probability / impact | Measure |
|---|---|---|---|
| R1 | Apple changes or removes Game Center functions that online play needs (`GKMatch`, `GKGameActivity`). | low / high | The core sees only `Transport`. Another transport needs no change to lobby, game or handover. |
| R2 | The network splits into two groups during a game of three or four people. Each group continues its own game. | low / medium | Known limit. The results of the two groups differ. There is no referee who could settle it (ADR-1). |
| R3 | A player who loses the connection cannot rejoin. | medium / medium | Rejoining is planned but postponed because of the effort. A rejoining device would need the missing packets, as in a handover. |
| R4 | Random opponents are rare: Game Center only matches players searching at the same moment. | high / medium | Invitations and party codes need no luck. The online count shows beforehand whether anybody searches (ADR-12). After 30 s computers fill free seats next to found players. With nobody found the player searches on or plays against computers. |
| R5 | With four people the host sends about 180 messages per second (computed, not measured). | medium / low | Measure with four real devices. If needed, the host bundles forwarded messages. |
| R6 | Players on Android cannot play with players on iPhone. An Android version would need another matchmaking service or a server. | certain / medium | No Android version so far. A shared protocol (`NetMessage` as JSON) would make cross-play possible later. |
| R7 | A compiler or library change breaks determinism between app versions with the same protocol version. | low / high | Integers only (ADR-3), the checksum every 20 ticks, release builds of one version for all platforms. |
| R8 | One developer maintains the app. | certain / medium | Rules in `docs/SPEC.md`, decisions in this documentation, assets from scripts, 226 package tests and app tests. |
| R9 | A player uses a modified app. The player can end a round without a winner (wrong checksum), let a computer opponent play for them, throw out other players as the host and report false best times to Game Center. | low / medium | Known limit: there is no referee (ADR-1). More lives, credits or income gain nothing, because every device computes the game itself (ADR-2). A guest cannot make other players surrender (section 8.3). |

## 11.2 Technical debt

| No. | Debt | Effect | Possible step |
|---|---|---|---|
| D5 | Game Center cannot be tested in the simulator. | Matchmaking and messages over Game Center need a test with two people on real devices. | `GameCenter` split into small files, pure rules in `GameCenterRulesTests`. Everything behind `Transport` tested in memory. |
| D7 | iCloud sync of own maps (`customMapCloudSync`) is behind a feature switch. | Own maps stay on the device they were made on. | Set up the iCloud capability and turn the sync on with version 1.2.1. |

## 11.3 Resolved technical debt

| No. | Debt | Resolution |
|---|---|---|
| D1 | `Network.swift` had about 1,400 lines: messages, lobby, lockstep, pause and handover in one file. | Split into `NetMessages`, `Lobby`, `NetworkMatch` with extensions for pause, players, rematch and handover. The round trip is measured in `RoundTripMeter`. |
| D2 | `GameController.swift` (about 780 lines) and `GameScreen.swift` (about 840 lines) mixed several tasks. | `GameController` now has about 450 lines and uses `GameHUD`, `OnlineRound`, `ConnectionMonitor` and `Scorekeeper`. `GameScreen` has 85 lines. Layouts and overlays have their own files. |
| D3 | Online games kept the computer opponents of simulation version 7, games on one device used version 10. | With protocol version 9 (version 1.2) all games play with the same computer opponents. |
| D4 | There were no UI tests. | Screen snapshots on three device sizes and XCUITest flows (`./build.sh uitest`). |
| D6 | The core package used `unsafeFlags(["-O"])` for debug builds. | `build.sh` passes the optimization from outside. The package can be used as a dependency again. |
| D8 | In the README, Game Center was still listed under "Open". | README updated. For known limits it points to section 11. |
| D9 | Views and models reached Game Center, records and sounds through `.shared`. | One composition root, services as protocols (ADR-11, section 8.13). |
| D10 | The rules of pause and handover were mixed with message handling in `NetworkMatch`. | State machines with pure transitions and their own tests (section 8.4). |
| D11 | `MultiplayerView`, `MapEditorView`, `GameReportView` and `MenuView` had 400 to 600 lines. | Split into smaller views, for example `MatchmakingStatus`, `MapEditorSidePanel`, `GameReportCharts`, `SetupView`. |
| D12 | Own maps only in debug and TestFlight builds, no network games on own maps. | Since version 1.2 in every build. The map travels as text with the round. Every guest checks it like an imported file (`MatchMap`). |
