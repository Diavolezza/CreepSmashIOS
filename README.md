# CreepSmash for iOS

A remake of the multiplayer tower defense game **CreepSmash** as an iPhone/iPad/Mac app in Swift. The original Java version was written in the summer semester of 2008 by ten computer science students in the course *Informatikprojekt 2* at HFT Stuttgart (University of Applied Sciences), supervised by Prof. Dr.-Ing. Gerhard Wanner.

One to four players – alone against up to three computers, or with friends online or nearby – landscape: your own board and your opponent's board side by side. Spend your credits on towers to defend, or send creeps to your opponent – every creep you send raises your income for good.

Blog post on how this remake was built with AI and where the limits were: [Rebuilding an old student project with AI](https://diavolezza.github.io/blog/2026/rebuilding-a-student-project-with-ai/) (also [in German](https://diavolezza.github.io/blog/2026/studierendenprojekt-mit-ki-neu-gebaut/)).

## Project layout

| Folder | Contents |
|---|---|
| `CreepSmashCore/` | Swift package without UI. `CreepSmashCore`: rules, values, deterministic simulation, network lockstep, computer opponent; `CreepSmashMapArt`: pictures of own maps (Core Graphics), used by the app and its Quick Look extensions; tests for both |
| `CreepSmash/` | iOS app (SwiftUI): menu, boards, controls, effects, sound, matchmaking |
| `CreepSmashTests/` | App tests: screen snapshots (`Snapshots/` holds the reference images per device) and unit tests of the app types |
| `CreepSmashUITests/` | UI tests of the main flows (XCUITest) |
| `CreepSmash.xcodeproj` | Xcode project (Xcode 16 or later; files in `CreepSmash/` are picked up automatically) |
| `Config/Info.plist` | Info.plist keys Xcode cannot generate (local network / Bonjour) |
| `docs/SPEC.md` | Game rules and values from the original, deliberate deviations |
| `docs/arc42/` | Architecture documentation following the arc42 template, in English and German, diagrams in Mermaid |
| `docs/energy.md` | Energy efficiency: what was measured, what was changed and what it brought (running record, rounds 1–4) |
| `docs/appstore/` | App Store texts (English, German), privacy policy and support page (`web/`), Game Center identifiers |
| `tools/` | Python scripts that generate the maps, the tower and creep sprites, the sound effects, the music, the logo and the app icon; App Store and Game Center setup (`appstore/`) |
| `tools/energy/` | Measurement scripts (Instruments Power Profiler and Time Profiler on the device, report scripts) |
| `tools/sbom/` | Generator of the SBOM `docs/sbom.cdx.json`; signed by the workflow in `.github/workflows/` |

## Energy efficiency

Energy is measured on the device with Instruments; [`docs/energy.md`](docs/energy.md) records what was
measured, what was changed and what it brought. Round 1: the start screen went from 10.1 % to 2.1 % CPU,
and the whole iPhone from 5.94 to 5.16 %/h of battery (−13 %) – but in a game, 20 % less CPU for the app
is only about 4 % less power for the whole phone, because display, radio and the system's base load
dominate. Round 3: an online game costs about 13 % more than the same game against the computer; bundling
the packets would have cut this extra to +9 % or +5 %, but the game stalled now and then – so a bundle is
still sent every tick: game feel comes first. Round 4, the final protocol: with shorter messages (−33 %
bytes) the extra for an online game came down to about +3 % (single measurement), and the game did not wait
once. The game itself rates each player's defense in Green IT
terms after the game (`docs/SPEC.md`, section 7, item 9).

## Build and run

1. Open `CreepSmash.xcodeproj` in Xcode.
2. For a real device: select your team under *Signing & Capabilities* of the *CreepSmash* target.
3. Pick an iPhone simulator or device and press ⌘R.

From the command line:

```sh
./build.sh            # test the game core + build the app for the simulator
./build.sh run        # also install and start it in the simulator
./build.sh demo       # start a game with autopilot, fast-forward, take a screenshot
./build.sh duo        # two simulators play each other over the local network
./build.sh duo quick  # same, using "quick game" instead of a code
./build.sh play       # two visible simulators: you vs. the autopilot over the network
./build.sh uitest     # snapshot and UI tests on an iPhone and an iPad simulator (uitest record: record the images again; uitest snapshots: without the UI flows)
./build.sh scenario   # online flows played through on three simulators of their own, checked in the network log (scenario rematch|pause|pauseout|lost|guestquit: only these)
./build.sh quad       # four simulators play one round (quad 3: three; quad 3 cpu: plus a computer; quad lobby: lobby screenshots; quad hostquit: the host leaves, another device takes over)
./build.sh shot …     # start the app invisibly with launch arguments, take a screenshot
./build.sh commit     # commit everything with the message in build/commit-msg.txt and push
./build.sh stop       # shut down all simulators
```

Output also goes to `build.log`. To test only the game core: `cd CreepSmashCore && swift test -c release -Xswiftc -enable-testing`
(optimized, as `build.sh` does it; without `-c release` the reference games take minutes instead of seconds).

## Also by the same developer

- **Appmeister**: updates for all the apps on your Mac
  ([GitHub](https://github.com/Diavolezza/Appmeister))
- **Wortuhr**: the time in words, for Mac, iPhone and iPad
  ([App Store](https://apps.apple.com/app/id6826591590), [GitHub](https://github.com/Diavolezza/wortuhr))
- **Puzzleknecht**: shows where a jigsaw piece belongs, for iPhone
  ([App Store](https://apps.apple.com/app/id6840569304), [GitHub](https://github.com/Diavolezza/Puzzleknecht))

## License

The remake's code, graphics, sounds and music are under the MIT License (see `LICENSE`); all of them
were made anew for this app, nothing is taken over from the original. The fonts Press Start 2P,
VT323 and Orbitron are under the SIL Open Font License 1.1 (OFL files next to the fonts). The game
idea, rules and values follow the original CreepSmash (2008), which was published under the GPLv3;
the tests use the path points of its map "Blue" (`OriginalBlueMap.swift`) to check the rules
against known values.

## SBOM

[`docs/sbom.cdx.json`](docs/sbom.cdx.json) is the software bill of materials (CycloneDX 1.6). The app has
no third-party code; the SBOM lists the own modules, the two fonts and the Apple frameworks it uses.
Regenerate it with `tools/sbom/sbom.py` (on a Mac with Xcode, or with `--sdk <iOS SDK version>`).
On every push that changes it, the workflow *Sign SBOM* signs it with Sigstore and commits the bundle
`docs/sbom.cdx.json.sigstore.json`. Check the signature with:

```sh
cosign verify-blob --bundle docs/sbom.cdx.json.sigstore.json \
  --certificate-identity https://github.com/Diavolezza/CreepSmashIOS/.github/workflows/sign-sbom.yml@refs/heads/main \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  docs/sbom.cdx.json
```

## Known limits

Risks and limits (for example: a player who loses the connection cannot rejoin) are listed in chapter 11
of the architecture documentation in `docs/arc42/`.

## Technical notes

- **Lockstep:** every device runs the full simulation; only commands with their execution tick are exchanged. The `Match` protocol hides where commands come from: `LocalMatch` plays against the computer, `NetworkMatch` against people on other devices (and computers computed on every device) over any `Transport`. The devices form a star around the host, who forwards the guests' packets; if the host is gone, the next player takes over (handover).
- **Determinism:** the core only uses integers (positions in milli-pixels), so all devices stay bit-identical. The devices exchange `Game.checksum()` every 20 ticks to detect divergence.
- **Matchmaking:** the player sees the same three options regardless of the network: *quick game for two*, *open a round* for two to four (shows a code; free seats can be given to computers) and *join* (from the list of open rounds nearby or with the code). Behind the scenes the app looks for the other player nearby via Bonjour (same Wi-Fi or peer-to-peer) and online via Game Center (invitations, random opponents, codes).
- **Languages:** English is the source language, German the translation (String Catalog). The flag on the start screen switches the language inside the app; without a choice the device language decides. `L("…")` in `AppLanguage.swift` looks up a text in the chosen language.
- **Records:** statistics, a leaderboard of the fastest wins per difficulty and number of opponents and tiered achievements are kept on the device (`Progress.swift` in the core, `ProgressStore.swift` in the app) and reported to Game Center leaderboards and achievements.
- **Services:** Game Center, the records, sounds, music and the routes of the map workshop exist once. `AppServices.live` (`Services.swift`) is the only place that names these shared instances: views read them from the SwiftUI environment, models (`GameController`, `Scorekeeper`, `OnlineRound`, `Matchmaker`) get them through their initializers as small protocols (`RecordKeeping`, `GameCenterRounds`, `GameSounds`), so tests hand in their own (`TestServices`).
- **Tests:** the core has unit tests plus reference games (`ReferenceGames.json`: whole games whose course must not change) and the recorded wire format of every network message (`MessageFormat.json`). The app has screen snapshots on three device sizes and XCUITest flows (`./build.sh uitest`).
- **Timing:** 20 ticks per second as in the original; rendering interpolates creep movement to the display refresh rate.
