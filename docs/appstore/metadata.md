# App Store Connect – metadata

Everything App Store Connect asks for when the app is created, in English (primary language) and German.
Character limits are Apple's; `tools/appstore/check.py` counts them.

## App information

| Field | Value |
|---|---|
| Name | CreepSmash |
| Bundle ID | de.wanner-it.creepsmash.game |
| SKU | creepsmash-ios |
| Primary language | English (U.S.) – German added as a second localization |
| Primary category | Games › Strategy |
| Secondary category | Games › Action |
| Content rights | Contains no third-party content (all graphics, sounds, music and maps are own work; fonts under the SIL Open Font License) |
| Copyright | 2026 Gerhard Wanner |
| Seller / provider | Gerhard Wanner (individual account) |
| Price | Free |
| Availability | All countries |
| Platforms | iPhone, iPad; Mac with Apple silicon ("Designed for iPad") and Apple Vision Pro: allow |

## URLs

| Field | Value |
|---|---|
| Privacy policy URL | https://diavolezza.github.io/creepsmash/privacy.html |
| Support URL | https://diavolezza.github.io/creepsmash/support.html |
| Marketing URL | (optional, none) |

The two pages are in `docs/appstore/web/` (both languages on one page each) and are published on GitHub Pages
from the repository Diavolezza/Diavolezza.github.io (folder `creepsmash/`, next to the site's legal notice).

## App privacy ("nutrition label")

- Data collection: **"No, we do not collect data from this app."**
- Reason: no accounts, no server, no analytics, no ads. Records and the saved game stay on the device; in a
  multiplayer game the player name and the game inputs go to the other devices – nearby directly over the local
  network, online through Game Center – and are not stored by anyone. Game Center is Apple's service; data
  Apple processes there is not declared by the developer.
- Privacy manifest: `CreepSmash/PrivacyInfo.xcprivacy` (no tracking, no collected data; UserDefaults with
  reason CA92.1).
- Export compliance: `ITSAppUsesNonExemptEncryption = NO` in `Config/Info.plist` (no own encryption).

## Age rating (questionnaire)

| Question | Answer |
|---|---|
| Cartoon or fantasy violence | Infrequent/mild (towers shoot abstract spaceships, which explode – no people, no blood) |
| Realistic violence, horror, sexual content, nudity, profanity, drugs, alcohol, tobacco, gambling, contests, medical topics, mature themes | None |
| Unrestricted web access | No |
| User-generated content, messaging or chat | No (only the player name is shown to the other players on the local network) |
| Advertising | No |
| In-app purchases, loot boxes | No |
| Parental controls, age assurance | No |

Expected result: 9+ because of the mild fantasy violence. Answering "none" would give 4+; the honest answer is
"infrequent/mild".

## Texts – English (U.S.)

**Subtitle** (max. 30)

```
Tower defense for 1–4 players
```

**Promotional text** (max. 170, can be changed at any time without a new version)

```
Defend or attack? Every creep you send raises your income. Play alone against up to three computers, or with friends online through Game Center or nearby.
```

**Keywords** (max. 100, comma-separated, no spaces; words from the name and subtitle count anyway)

```
td,strategy,creeps,towers,online,local,offline,retro,arcade,wifi,friends,pvp,maze,defence,party
```

**Description** (max. 4000)

```
CreepSmash is a tower defense game for one to four players: alone against up to three computers or with friends – online through Game Center or on devices nearby. Every player has a board with the same path. You build towers that shoot down the creeps walking along your path, and you send creeps to the next player. Every creep you send raises your income for good. So every credit is a decision: defense now, or more income later.

HOW IT WORKS
• Everyone starts with 20 lives. A creep that reaches the end of your path costs you a life and walks on to the next player.
• 6 tower types: laser, slowing laser, splash laser, rockets, rapid fire and the Ultimate tower, each with several levels.
• 16 creep types, from cheap swarms to the Fat Colossus. White creeps cannot be slowed down.
• Every tower aims at the nearest, farthest, fastest, strongest or weakest creep.
• The last player with lives left wins.

HOW TO PLAY
• Against 1 to 3 computer opponents on three levels. Every computer plays in its own style.
• Online for 2 to 4 people through Game Center: invite friends, find random opponents or share a code. After the game: rematch.
• Nearby for 2 to 4 people on the same Wi-Fi network or peer-to-peer: no account, no server, no internet.
• Free seats can be given to computers. If the host leaves, another player takes over.
• 14 maps, 8 of them with special sections from the original game: fast lanes, portals, laps, dead ends and crossings.
• Games against the computer are saved and can be continued later.

AFTER THE GAME
• An evaluation with income, lives, attack and defense over the whole game.
• Your defense seen with Green IT eyes: how much you stopped, how much of your towers' capacity was actually used, and how much of your income went into defense. Building far more than you need is the same waste as in a data center.
• Leaderboard, statistics and 17 achievements, stored on your device.

ABOUT
CreepSmash was written in Java in 2008 by ten computer science students at HFT Stuttgart, University of Applied Sciences. This is a new version for iPhone, iPad and Mac with new graphics, sounds, music and maps.

No ads, no in-app purchases, no tracking. In English and German.
```

## Texts – German

**Untertitel** (max. 30)

```
Tower Defense für 1–4 Spieler
```

**Werbetext** (max. 170)

```
Verteidigen oder angreifen? Jeder Creep, den du schickst, erhöht dein Einkommen. Spiel allein gegen bis zu drei Computer oder mit Freunden online oder in der Nähe.
```

**Schlüsselwörter** (max. 100)

```
td,strategie,türme,creeps,mehrspieler,online,lokal,offline,retro,wlan,freunde,duell,verteidigung
```

**Beschreibung** (max. 4000)

```
CreepSmash ist ein Tower-Defense-Spiel für einen bis vier Spieler: allein gegen bis zu drei Computer oder mit Freunden – online über Game Center oder auf Geräten in der Nähe. Jeder hat ein Spielfeld mit demselben Weg. Du baust Türme, die die Creeps auf deinem Weg abschießen, und du schickst Creeps zum nächsten Spieler. Jeder Creep, den du schickst, erhöht dein Einkommen dauerhaft. Jeder Credit ist also eine Entscheidung: jetzt verteidigen oder später mehr verdienen.

SO FUNKTIONIERT ES
• Jeder beginnt mit 20 Leben. Ein Creep, der das Ende deines Wegs erreicht, kostet ein Leben und läuft beim nächsten Spieler weiter.
• 6 Turmarten: Laser, Bremslaser, Splash-Laser, Raketen, Schnellfeuer und der Ultimate-Turm, jeweils mit mehreren Stufen.
• 16 Creep-Arten, vom billigen Schwarm bis zum Fat Colossus. Weiße Creeps lassen sich nicht bremsen.
• Jeder Turm zielt auf den nächsten, fernsten, schnellsten, stärksten oder schwächsten Creep.
• Wer als Letzter noch Leben hat, gewinnt.

SO WIRD GESPIELT
• Gegen 1 bis 3 Computer in drei Stärken. Jeder Computer hat seinen eigenen Spielstil.
• Online für 2 bis 4 Personen über Game Center: Freunde einladen, zufällige Gegner finden oder einen Code teilen. Nach dem Spiel: Revanche.
• In der Nähe für 2 bis 4 Personen im selben WLAN oder direkt von Gerät zu Gerät: ohne Konto, ohne Server, ohne Internet.
• Freie Plätze können Computer übernehmen. Geht der Eröffner, übernimmt ein anderer Spieler.
• 14 Karten, 8 davon mit Besonderheiten aus dem Originalspiel: Schnellbahnen, Portale, Runden, Sackgassen und Kreuzungen.
• Spiele gegen den Computer werden gespeichert und lassen sich später fortsetzen.

NACH DEM SPIEL
• Eine Auswertung mit Einkommen, Leben, Angriff und Abwehr über das ganze Spiel.
• Deine Abwehr aus Green-IT-Sicht: wie viel du abgewehrt hast, wie viel der Kapazität deiner Türme wirklich genutzt wurde und welcher Anteil deines Einkommens in die Abwehr ging. Wer weit mehr baut als nötig, verschwendet wie ein überdimensioniertes Rechenzentrum.
• Bestenliste, Statistik und 17 Erfolge, gespeichert auf deinem Gerät.

ÜBER DAS SPIEL
CreepSmash entstand 2008 in Java als Projekt von zehn Informatik-Studierenden an der Hochschule für Technik Stuttgart. Dies ist eine Neuauflage für iPhone, iPad und Mac mit neuer Grafik, neuen Klängen, neuer Musik und neuen Karten.

Keine Werbung, keine In-App-Käufe, kein Tracking. Auf Deutsch und Englisch.
```

## What's new in version 1.2

**What's new** (max. 4000)

```
Your own maps: In the map workshop you draw paths, fast lanes, jumps and obstacles in six worlds. Before you share a map, you play it once against the computer.

Play with friends: When you invite friends, share a code or play nearby, you can pick one of your own maps. The others get it with the round and keep it under "From friends". You can also send maps as a file, for example via AirDrop.

Random opponents: The search now takes at most 30 seconds and shows the time left. If nobody is found, you can keep searching or play against the computer.

Online games now use the same computer players as games on one device.

Important: Version 1.2 only plays online with 1.2. Please ask your friends to update.
```

**Neuerungen** (max. 4000)

```
Eigene Karten: In der Kartenwerkstatt zeichnest du Bahnen, Schnellspuren, Sprünge und Hindernisse in sechs Welten. Vor dem Teilen spielst du jede Karte einmal gegen den Computer.

Mit Freunden spielen: Bei Einladung, Code oder in der Nähe wählst du eine eigene Karte. Die anderen bekommen sie mit der Runde und behalten sie unter „Von Freunden“. Karten lassen sich auch als Datei verschicken, etwa per AirDrop.

Zufällige Gegner: Die Suche dauert jetzt höchstens 30 Sekunden und zeigt die Restzeit. Findet sie niemanden, kannst du weitersuchen oder gegen den Computer spielen.

Online spielen jetzt dieselben Computer wie auf dem Gerät.

Wichtig: Version 1.2 spielt online nur mit 1.2 zusammen. Bitte sagt euren Mitspielern, dass sie aktualisieren sollen.
```

## Notes for App Review

```
0. New in 1.2: player-made maps
Version 1.2 adds player-made maps. A map is only geometry on a 16x16 grid (path cells, fast lanes, jumps, obstacles from a fixed set) plus a name of at most 24 characters. There is no public gallery, no server and no accounts. Maps only reach other players who deliberately join a round (Game Center invitation or code, or local network) or open a .creepmap file someone sent them. Received maps can be deleted at any time. To see the feature: Main menu > Map workshop (fourth button at the top left) > New map.

1. Screen recording
A screen recording of the typical flow on an iPhone was attached to the reply for version 1.0 (Guideline 2.1). The app has no account registration, no login of its own and no paid content; the only user-generated content are the maps described in 0.

2. Purpose and target audience
CreepSmash is a free strategy game (tower defense) for one to four players, for everyone who likes short strategic matches, from about 9 years. Each player defends a board with towers and sends "creeps" to the next player; every creep sent raises the player's income, so each decision weighs defense against growth. It can be played alone against one to three computer opponents, or with friends online through Game Center or on devices nearby. It is a new version of a game that ten students at HFT Stuttgart wrote in 2008 under my supervision. An evaluation after each game rates the defense in Green IT terms, which makes the game useful in teaching.

3. Setup and main features
No account, login or sample files are needed. After launching:
- "Vs computer": choose a map, 1 to 3 computer opponents and the difficulty, then "Start game". Tap a tower on the left and a free cell to build; tap a built tower to upgrade, sell or change its target; tap a creep on the right to send it. The pause button pauses; a game against the computer can be continued later.
- Trophy button (top left): records with best times (worldwide and friends from Game Center when the player is signed in, otherwise the records on the device), statistics and achievements; "Evaluate the last game" shows the evaluation.
- "?" button: how to play; "i" button: credits; gear: options (sound, music, and the name when not signed in to Game Center); flag: language (English or German).
- "Multiplayer" > "Online" (new in 1.1; needs Game Center and a second device signed in with another Game Center account): "Invite friends" opens Apple's invitation screen, then the inviter chooses the map and taps "Start" in the waiting room; "Random opponents" searches for 30 seconds; with at least one other person found the round starts and computers take the free seats, with nobody found the player can search again or play against the computer; "Share a code" (iOS 26) creates a Game Center party code that the others enter under "Share a code". After the game, "Rematch" starts the next round with the same people; a player who is out can tap "Watch". Without Game Center the page explains how to sign in.
- "Multiplayer" > "Nearby": games for 2 to 4 people on the local network (needs a second device with the app): one device taps "Open a round" > "Open", the other selects the round in the list > "Join", then the first taps "Start". "Quick game for two" pairs two devices that both tap it. The app asks for permission to use the local network the first time.

4. External services
Only Apple's Game Center, for leaderboards, achievements and online games (invitations, matchmaking, party codes and the messages between the devices during an online game); it is optional and everything except online games works without signing in. When the connection to the last opponent of an online game is lost, the app loads Apple's page https://www.apple.com/library/test/success.html once to find out whether its own device is still online. No server of its own, no other authentication, no payments, no analytics, no ads, no AI service. Games nearby connect the devices directly on the local network (Bonjour and peer-to-peer Wi-Fi through Apple's Network framework). Records, settings and a saved game stay on the device.

5. Regional differences
None. The app works the same in all regions. The interface is in English or German, following the device language, and can be switched in the app.

6. Regulated industry and third-party material
No regulated industry, no protected third-party material. All graphics, sounds, music and maps were made for this app; the fonts Press Start 2P and VT323 are used under the SIL Open Font License. The game idea comes from the 2008 student project I supervised; this version is a complete new implementation.
```

## Screenshots

Generated with `./build.sh script` and `tools/appstore/screenshots.sh` (iPhone and iPhone Duo landscape, iPad portrait, both languages):

| Display | Simulator | Size (px) |
|---|---|---|
| iPhone 6.9" | iPhone 18 Pro Max | 2868 × 1320 |
| iPad 13" | iPad Pro 13-inch (M5) | 2064 × 2752 |
| iPhone 6.1"/6.3" (what App Store Connect asks for) | scaled from the 6.9" shots | 2622 × 1206 |
| iPhone Duo, inner display (optional until 2027) | iPhone Duo (iOS 27.1), unfolded in the Device Hub of Xcode | 2853 × 2007 |

App Store Connect currently asks for the medium iPhone display: upload `iphone-6.3/`. Output:
`build/appstore/<language>/<device>/NN-<name>.png`
(not in git).
