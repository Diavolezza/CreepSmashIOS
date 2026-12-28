# 5 Bausteinsicht

## 5.1 Whitebox Gesamtsystem (Ebene 1)

Begründung: Aufteilung nach ADR-4. Was auf jedem Gerät gleich gerechnet werden muss, liegt in
`CreepSmashCore`. Die App verbindet den Kern mit Bildschirm, Netz und Speicher. Externe Partner wie in
Abschnitt 3. App Store und Support-Seiten haben zur Laufzeit keine Schnittstelle und fehlen.

```mermaid
flowchart TB
    player([Spieler])
    others([Andere Geräte<br/>der Runde])
    gc[Game Center]
    ck[CloudKit]
    files[Dateien, AirDrop,<br/>Nachrichten, Mail]
    apple[www.apple.com]
    dev([Entwickler])

    subgraph app["CreepSmash-App (Target CreepSmash, Ordner CreepSmash/)"]
        ui[Oberfläche<br/>SwiftUI-Views]
        ctrl[Spielsteuerung<br/>GameController]
        mm[Spielersuche<br/>Matchmaker, NearbyFinder, GameCenter]
        svc[Gerätedienste<br/>Speicher, Ton, Sprache,<br/>ConnectionCheck, NetLog,<br/>OnlinePresence]
    end
    core[["CreepSmashCore<br/>(Swift-Paket, ohne Oberfläche)"]]
    art[["CreepSmashMapArt<br/>(dasselbe Paket)"]]
    ext["App-Erweiterungen<br/>MapPreview, MapThumbnail"]
    tools["tools/<br/>(Python und Shell, nur auf dem Mac)"]

    player <--> ui
    ui --> ctrl
    ui --> mm
    ui --> svc
    ctrl --> core
    mm --> core
    svc --> core
    ext --> art
    svc --> art
    ui --> art
    art --> core
    mm <-- "GameKit" --> gc
    mm <-- "TCP über Bonjour" --> others
    gc <--> others
    svc <-- ".creepmap-Dateien" --> files
    files --> ext
    svc <-- "Online-Anzeige" --> ck
    svc -- "Testseite nach<br/>Verbindungsabbruch" --> apple
    svc -- "Netzwerkprotokoll<br/>(Testversionen)" --> dev
    tools -. "erzeugt Karten, Sprites,<br/>Töne, Musik, Icon" .-> app
    tools -. "erzeugt BuiltInMaps.swift" .-> core
```

Importe: Der Kern nutzt nur Foundation und CryptoKit (IDs eigener Karten). Kartenbilder brauchen Core
Graphics und ImageIO und liegen deshalb in der zweiten Bibliothek, `CreepSmashMapArt`. Keine der beiden
importiert SwiftUI, GameKit oder das Network-Framework.

| Baustein | Verantwortung | Schnittstellen | Ort |
|---|---|---|---|
| CreepSmashCore | Regeln und Werte, deterministische Simulation, Computergegner, Lockstep, Warteraum, Host-Übergabe, Karten und Editorlogik, gespeicherte Spiele, Statistik, Erfolge. 27 Dateien, etwa 6.500 Zeilen, 220 Tests. | Bietet `Match`, `Game`, `CustomMap`. Erwartet `Transport`, `CloudKeyValueStore`. | `CreepSmashCore/Sources/CreepSmashCore/`, Tests in `CreepSmashCore/Tests/`. App-Tests: `CreepSmashTests/`, `CreepSmashUITests/`. |
| CreepSmashMapArt | Zeichnet Kartenbilder (Core Graphics) für Werkstatt, Spielfelder eigener Karten und Quick Look. Die App hält sie im Cache. | Bietet `MapRenderer`. Nutzt `CustomMap`. | `CreepSmashCore/Sources/CreepSmashMapArt/`, 6 Tests |
| Oberfläche | Startbildschirm, Spieleinstellungen, Mehrspieler, Spielbildschirm, Ergebnis, Rekorde, Kartenwerkstatt und Editor, Optionen, Credits | Touch, Tastatur, Zeiger | Alle übrigen Dateien in `CreepSmash/`, z. B. `*View.swift`, `GameScreen.swift`, `GameLayouts.swift`, `*Overlay*.swift`, `ControlPanel.swift` |
| Spielsteuerung | Führt ein Spiel im Takt der Anzeige aus, macht aus Tipps Befehle und aus Ereignissen Effekte und Ton, bereitet das HUD auf, speichert Spiele | Nutzt `Match` | `CreepSmash/GameController.swift`, `GameHUD.swift`, `OnlineRound.swift`, `ConnectionMonitor.swift`, `Scorekeeper.swift`, `GameResult.swift`, `Effects.swift` |
| Spielersuche | Findet Spieler in der Nähe (Bonjour) oder über Game Center, führt den Warteraum bis zum Start | GameKit, Network-Framework. Liefert die `Transport`-Implementierungen. | `CreepSmash/Matchmaker.swift`, `Nearby.swift`, `GameCenter*.swift`, `GameCenterSession.swift` |
| Gerätedienste | Rekorde (`ProgressStore`), gespeichertes Spiel (`SavedGameStore`), eigene Karten und Teilen (`CustomMapLibrary`, `MapSharing`), Ton und Musik (`SoundManager`), Sprache (`AppLanguage`), Online-Prüfung (`ConnectionCheck`), Online-Anzeige (`OnlinePresence`), Netzwerkprotokoll (`NetLog`), Funktionsschalter (`Features`), Composition Root (`AppServices`) | `UserDefaults`, Dateien, Teilen-Dialog, `NWPathMonitor`, HTTPS, CloudKit | `CreepSmash/*Store.swift`, `CustomMapLibrary.swift`, `MapSharing.swift`, `SoundManager.swift`, `AppLanguage.swift`, `ConnectionCheck.swift`, `OnlinePresence.swift`, `NetLog.swift`, `Features.swift`, `Services.swift` |
| App-Erweiterungen | `MapPreview`: `.creepmap` in Quick Look. `MapThumbnail`: ihr Symbol in der Dateien-App. | Quick-Look-Erweiterungspunkte. Nutzen `MapRenderer`, `CustomMap`. | `MapPreview/`, `MapThumbnail/` |
| tools/ | Erzeugt Karten, Sprites, Soundeffekte, Musik, Logo, App-Icon. Energiemessung, Einrichtung von App Store und Game Center. | Schreibt `Assets.xcassets`, `Sounds/`, `BuiltInMaps.swift`. App Store Connect API. | `tools/`, `build.sh` |

Test-Einstiege: `LaunchScenario.swift`, `LaunchSamples.swift` (Startargumente für Tests und Screenshots),
`EnergyCounters.swift` (nur mit `ENERGY`). Offene Punkte: Abschnitt 11.

### Wichtige Schnittstellen

| Schnittstelle | Definiert in | Zweck |
|---|---|---|
| `Match` | `CreepSmashCore/Match.swift` | Ein laufendes Spiel. `issue(_:)`: Befehl des lokalen Spielers. `advance()`: ein Tick, oder `false`, solange auf andere gewartet wird. `GameController` weiß nicht, ob die Gegner Computer oder Menschen sind. |
| `Transport` | `CreepSmashCore/NetMessages.swift` | Verbindung zu einem anderen Gerät: vollständig, in Reihenfolge, ohne Verlust. Umgesetzt von `StreamTransport` (TCP, in der Nähe) und den Verbindungen eines `MeshLink` (Game Center). |
| `CloudKeyValueStore` | `CreepSmashCore/CustomMapStore.swift` | iCloud-Key-Value-Speicher hinter einem Protokoll, damit der Kartenspeicher ohne iCloud testbar ist |

## 5.2 Ebene 2: CreepSmashCore

Begründung: Aufteilung nach Änderungsgrund. Regeln und Simulation ändern sich mit Spieldesign und
Simulationsversion, der Netzwerkteil mit der Protokollversion, die Karten mit dem Kartenformat. `Match`
verbirgt, ob die Gegner lokale Bots oder andere Geräte sind.

```mermaid
flowchart TB
    subgraph match["Match"]
        lm[LocalMatch]
        nm[NetworkMatch]
    end
    subgraph net["Netzwerk"]
        lobby[HostLobby / GuestLobby]
        msg[NetMessage, NetBundle]
        tp{{Transport}}
        mesh[MeshLink, MeshHandover]
    end
    game[Game<br/>Simulation aller Spielfelder]
    rules[Rules, TowerKind, CreepType,<br/>Command, Entities]
    bot[Bot<br/>Computergegner]
    subgraph maps["Karten"]
        gm[GameMap, BuiltInMaps]
        cm[CustomMap, MapFile, MapEditor,<br/>MapTempo, CustomMapStore]
    end
    saved[SavedGame]
    prog[Progress<br/>Statistik, Rekorde, Erfolge]

    lm --> game
    lm --> bot
    lm --> saved
    nm --> game
    nm --> bot
    nm --> msg
    nm --> tp
    lobby --> msg
    lobby --> tp
    mesh -. setzt um .-> tp
    game --> rules
    game --> gm
    bot --> game
    cm --> gm
    prog --> game
```

| Baustein | Dateien | Verantwortung |
|---|---|---|
| Game | `Game.swift`, `Entities.swift`, `IntMath.swift` | Zustand aller Spielfelder. `step()` rechnet einen Tick: fällige Befehle, Türme, Creeps, angekommene Creeps weitergeben, Einkommen, Spielende. Die Reihenfolge in `step()` gehört zu den Regeln. |
| Regeln und Typen | `Rules.swift`, `TowerType.swift`, `CreepType.swift`, `Command.swift` | Werte aus dem Original (16 Creeps, 6 Türme mit bis zu 4 Stufen), Befehle, Ereignisse, Ablehnungsgründe |
| Bot | `Bot.swift` | Computergegner: drei Stärken, Spielstil je Spiel gezogen. Gleicher Startwert, also auf jedem Gerät dieselben Befehle. |
| LocalMatch | `Match.swift` | Spiel auf einem Gerät: holt die Befehle der Bots und plant sie ein, zeichnet die Eingaben des Spielers für `SavedGame` auf |
| NetworkMatch | `NetworkMatch.swift`, `+Pause`, `+Players`, `+Rematch`, `+Handover`, `RoundTripMeter.swift` | Lockstep mit anderen Geräten: sendet Bündel, wartet auf alle Personen im Spiel, misst den Rundlauf, vergleicht Prüfsummen, Pause, Aufgabe, Übergabe |
| HostLobby, GuestLobby | `Lobby.swift` | Plätze vor dem Start. Der Host setzt Gäste in der Reihenfolge ihrer Ankunft, gibt freie Plätze an Computer, sendet `welcome` mit dem `MatchSetup`. |
| NetMessage | `NetMessages.swift` | Alle Nachrichten als JSON. Definiert `protocolVersion`, `simulationVersion`, `MatchMap`. |
| MeshLink, MeshHandover | `MeshLink.swift` | Macht aus einem Game-Center-Match (alle mit allen) Punkt-zu-Punkt-`Transport`s. Wählt, wer die Runde eröffnet, verbindet für eine Übergabe. |
| Karten | `GameMap.swift`, `BuiltInMaps.swift`, `CustomMap.swift`, `MapFile.swift`, `MapEditor.swift`, `MapTempo.swift`, `CustomMapStore.swift` | Weg und gesperrte Felder, 14 eingebaute Karten, Format und Regeln eigener Karten, Editorlogik, Speicher. Bilder: `CreepSmashMapArt`. |
| SavedGame | `SavedGame.swift` | Setup und Eingaben eines Spiels gegen den Computer, zum Fortsetzen nachgespielt |
| Progress | `Progress.swift` | Statistik je Spiel, Auswertung der Abwehr, schnellste Siege, Erfolge |

## 5.3 Ebene 2: CreepSmash-App

Begründung: Views zeigen Zustand und geben Eingaben weiter. Selbst speichern sie nur kleine
Anzeigeeinstellungen (zuletzt gezeigter Reiter). `CreepSmashApp` erzeugt das `Match`, `GameController`
führt es aus. Die Spielersuche ist getrennt, weil sie mit dem Start endet. GameKit, Netz, Spieldaten und Ton
haben je einen eigenen Typ. `AppServices.live` (`Services.swift`) ist die Composition Root: Nur dort steht
`.shared` (Ausnahmen in Abschnitt 8.13). Views lesen Dienste aus dem SwiftUI-Environment. `GameController`, `Scorekeeper`, `OnlineRound`
und `Matchmaker` bekommen sie als kleine Protokolle (`RecordKeeping`, `GameCenterRounds`, `GameSounds`)
über ihre Initialisierer. Tests können so eigene übergeben.

```mermaid
flowchart TB
    root[CreepSmashApp, RootView]
    menu[MenuView, SetupView,<br/>MapCard, RulesView]
    mp[MultiplayerView, MatchmakingStatus,<br/>OnlineView]
    gs[GameScreen, GameLayouts, Overlays,<br/>BoardView, ControlPanel, GroupViews]
    rep[GameReportView, GameReportCharts,<br/>HallOfFameView]
    ws[MapWorkshopView, MapEditorView,<br/>MapEditorSidePanel, MapEditorTools]
    svcs[AppServices]

    gctl[GameController, GameHUD]
    round[OnlineRound, ConnectionMonitor]
    score[Scorekeeper]
    fx[EffectStore]
    mmk[Matchmaker]
    near[NearbyFinder, StreamTransport]
    gcs[GameCenter, GameCenterSession]
    cc[ConnectionCheck]
    pres[OnlinePresence]
    stores[ProgressStore, SavedGameStore,<br/>CustomMapLibrary]
    sound[SoundManager]

    root --> svcs
    svcs -. "Environment" .-> gcs
    svcs -. "Environment" .-> stores
    svcs -. "Environment" .-> sound
    root --> menu
    root --> mp
    root --> gs
    root --> rep
    root --> ws
    root --> pres
    mp --> mmk
    mp --> pres
    mmk --> pres
    mmk --> near
    mmk --> gcs
    gs --> gctl
    gctl --> fx
    gctl --> sound
    gctl --> round
    gctl --> score
    score --> stores
    round --> cc
    rep --> stores
    ws --> stores
```

| Baustein | Verantwortung |
|---|---|
| `AppServices` | Erzeugt die Dienste einmal (Game Center, Rekorde, Ton, Musik, Weg zur Werkstatt, Karteneingang), gibt sie an Views und Modelle (Abschnitt 8.13) |
| `GameController`, `GameHUD` | Besitzt das `Match`. Je Bildwiederholung: alle fälligen Ticks (höchstens 5 pro Bild), Positionen für die Interpolation, Ereignisse an Effekte und Ton, Speichern alle 30 s Spielzeit. Nach dem Ende hören die Spielfelder auf zu zeichnen, sobald die letzten Effekte vorbei sind (online erst, wenn niemand mehr spielt). `GameHUD`: Werte für Kopfzeile und Bedienfeld, jeder einzeln beobachtet und nur bei einer Änderung gesetzt. |
| `OnlineRound`, `ConnectionMonitor` | Online-Seite eines Spiels: Zustand und Ereignisse des `NetworkMatch`, gemeinsame Pause, Übergabe, Revanche, Texte bei Verbindungsproblemen. `ConnectionMonitor`: auf wen das Spiel wartet, langsame Verbindung. |
| `Scorekeeper` | Statistik während des Spiels, gespeichertes Spiel für „Später weiterspielen“. Am Ende: Rekorde, Erfolge, Einträge in Bestenlisten. |
| `EffectStore` | Kurze Anzeigeeffekte (Laser, Explosionen, aufsteigende Zahlen, Zielen der Türme). Kein Spielzustand. |
| `Matchmaker` | Ein Zustandsautomat für alle Wege in eine Runde: schnelles Spiel, Code, Beitreten, Einladung, zufällige Gegner, Party-Code. Erzeugt Warteraum und `NetworkMatch`. |
| `NearbyFinder`, `StreamTransport` | Bonjour-Anmeldung und -Suche, TCP mit Längenangabe vor jeder Nachricht |
| `GameCenter`, `GameCenterSession` | Anmeldung, Bestenlisten, Erfolge, Spielanfragen, Party-Codes. `GameCenterSession` wartet bis zu 30 s auf alle Spieler eines `GKMatch` und gibt es dann als `MeshLink` weiter. |
| `ConnectionCheck` | Beobachtet Netzverbindung und Zeit im Hintergrund. Nach einem Verbindungsabbruch: War dieses Gerät online? (Abschnitt 6.4) |
| `OnlinePresence` | Speichert in CloudKit einen Eintrag, solange die App im Vordergrund ist. Zählt für die Mehrspielerseite, wie viele andere online sind und wie viele davon zufällige Gegner suchen. |
| Speicher | Rekorde in `UserDefaults`, gespeichertes Spiel und eigene Karten in Application Support, Kartenbilder in Caches |

## 5.4 Zusammenspiel über die Ebenen

Dieses Bild zeigt absichtlich mehrere Ebenen auf einmal: Nachbarsysteme, die App, den Spielkern und einzelne
Klassen. Die einzelnen Ebenen stehen in 5.1 bis 5.3. Hier ist zu sehen, wie die Bausteine zusammenarbeiten, zum
Beispiel vom Tippen in der Oberfläche bis zur Berechnung in `Game`.

[![Zusammenspiel der Bausteine von CreepSmash: App, Spielkern CreepSmashCore und die Dienste von Apple](../images/architecture.de.svg)](https://diavolezza.github.io/creepsmash/architektur.html)

Die grünen Pfeile zeigen den Ablauf eines Spiels. Der Warteraum gehört im Bild zum `Matchmaker`, sein Code liegt
in `CreepSmashCore`. Nicht im Bild sind Ton, Musik, die Online-Prüfung und `tools/`.

Auf der [interaktiven Seite](https://diavolezza.github.io/creepsmash/architektur.html) lassen sich die Bausteine anklicken. Dort
stehen Erklärungen und Links zum Code.
