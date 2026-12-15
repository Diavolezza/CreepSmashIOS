# 5 Bausteinsicht

## 5.1 Whitebox Gesamtsystem (Ebene 1)

Begründung: Die Aufteilung folgt ADR-4. Alles, was auf jedem Gerät gleich gerechnet werden muss, liegt in
`CreepSmashCore`. Die App verbindet den Kern mit dem Bildschirm, dem Netz und dem Speicher des Geräts. Die
externen Partner sind die des fachlichen und technischen Kontexts (Abschnitt 3). App Store und
Support-Seiten haben zur Laufzeit keine Schnittstelle und fehlen deshalb.

```mermaid
flowchart TB
    player([Spieler])
    others([Andere Geräte<br/>der Runde])
    gc[Game Center]
    files[Dateien, AirDrop,<br/>Nachrichten, Mail]
    apple[www.apple.com]
    dev([Entwickler])

    subgraph app["CreepSmash-App (Target CreepSmash, Ordner CreepSmash/)"]
        ui[Oberfläche<br/>SwiftUI-Views]
        ctrl[Spielsteuerung<br/>GameController]
        mm[Spielersuche<br/>Matchmaker, NearbyFinder, GameCenter]
        svc[Gerätedienste<br/>Speicher, Ton, Sprache,<br/>ConnectionCheck, NetLog]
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
    svc -- "Testseite nach<br/>Verbindungsabbruch" --> apple
    svc -- "Netzwerkprotokoll<br/>(Testversionen)" --> dev
    tools -. "erzeugt Karten, Sprites,<br/>Töne, Musik, Icon" .-> app
    tools -. "erzeugt BuiltInMaps.swift" .-> core
```

Der Kern importiert nur Foundation und für die IDs eigener Karten CryptoKit. Kartenbilder brauchen Core
Graphics und ImageIO. Sie entstehen in der zweiten Bibliothek des Pakets, `CreepSmashMapArt`. Keine der
beiden Bibliotheken importiert SwiftUI, GameKit oder das Network-Framework.

| Baustein | Verantwortung | Schnittstellen | Ort |
|---|---|---|---|
| CreepSmashCore | Spielregeln und Werte, deterministische Simulation aller Spielfelder, Computergegner, Lockstep-Protokoll, Warteraum, Host-Übergabe, Karten und Karteneditor, gespeicherte Spiele, Statistik und Erfolge. 27 Quelldateien, etwa 6.500 Zeilen, 207 Tests. | Bietet `Match`, `Game`, `CustomMap`. Erwartet `Transport` und `CloudKeyValueStore`. | `CreepSmashCore/Sources/CreepSmashCore/`, Tests in `CreepSmashCore/Tests/`. App-Tests in `CreepSmashTests/` und `CreepSmashUITests/`. |
| CreepSmashMapArt | Zeichnet Kartenbilder mit Core Graphics für die Werkstatt, die Spielfelder eigener Karten und die Quick-Look-Erweiterungen. Die App hält die Bilder im Cache. | Bietet `MapRenderer`. Nutzt `CustomMap` aus dem Kern. | `CreepSmashCore/Sources/CreepSmashMapArt/`, 6 Tests |
| Oberfläche | Startbildschirm, Spieleinstellungen, Mehrspieler-Seite, Spielbildschirm mit Spielfeldern und Bedienelementen, Ergebnis und Auswertung, Rekorde, Kartenwerkstatt und Editor, Optionen, Credits. | Eingaben des Spielers über Touch, Tastatur und Zeiger | `CreepSmash/*View.swift`, `GameScreen.swift`, `GameLayouts.swift`, `*Overlay*.swift`, `BoardView.swift`, `ControlPanel.swift` |
| Spielsteuerung | Führt ein Spiel im Takt der Anzeige aus, macht aus Tipps Befehle, sammelt Ereignisse für Effekte und Ton, bereitet die angezeigten Werte (HUD) auf, speichert Spiele. | Nutzt `Match` | `CreepSmash/GameController.swift`, `GameHUD.swift`, `OnlineRound.swift`, `ConnectionMonitor.swift`, `Scorekeeper.swift`, `Effects.swift` |
| Spielersuche | Findet andere Spieler in der Nähe (Bonjour) oder über Game Center und führt den Warteraum bis zum Spielstart. | GameKit, Network-Framework. Liefert die `Transport`-Implementierungen. | `CreepSmash/Matchmaker.swift`, `Nearby.swift`, `GameCenter*.swift`, `GameCenterSession.swift` |
| Gerätedienste | Dauerhafte Rekorde (`ProgressStore`), gespeichertes Spiel (`SavedGameStore`), eigene Karten und ihr Austausch (`CustomMapLibrary`, `MapSharing`), Ton und Musik (`SoundManager`), Sprache (`AppLanguage`), Prüfung nach einem Verbindungsabbruch (`ConnectionCheck`), Netzwerkprotokoll für Testversionen (`NetLog`), Schalter für unfertige Funktionen (`Features`). | `UserDefaults`, Dateien, Teilen-Dialog, `NWPathMonitor`, HTTPS | `CreepSmash/*Store.swift`, `CustomMapLibrary.swift`, `MapSharing.swift`, `SoundManager.swift`, `AppLanguage.swift`, `ConnectionCheck.swift`, `NetLog.swift`, `Features.swift`, `Services.swift` |
| App-Erweiterungen | `MapPreview` zeigt eine `.creepmap`-Datei in Quick Look. `MapThumbnail` zeichnet ihr Symbol in der Dateien-App. | Quick-Look-Erweiterungspunkte von iOS. Nutzen `MapRenderer` und `CustomMap`. | `MapPreview/`, `MapThumbnail/` |
| tools/ | Erzeugt die 14 Karten, die Sprites der Türme und Creeps, die Soundeffekte, die Musik, das Logo und das App-Icon. Enthält die Skripte für Energiemessungen sowie die Einrichtung von App Store und Game Center. | Schreibt in `CreepSmash/Assets.xcassets`, `CreepSmash/Sounds/` und `BuiltInMaps.swift`. App Store Connect API. | `tools/`, `build.sh` |

Offene Punkte der Bausteine stehen in Abschnitt 11.

### Wichtige Schnittstellen

| Schnittstelle | Definiert in | Zweck |
|---|---|---|
| `Match` | `CreepSmashCore/Match.swift` | Ein laufendes Spiel: `issue(_:)` für einen Befehl des lokalen Spielers, `advance()` rechnet einen Tick oder gibt `false` zurück, solange auf andere Spieler gewartet wird. `GameController` hängt nicht davon ab, ob die Gegner Computer oder Menschen sind. |
| `Transport` | `CreepSmashCore/NetMessages.swift` | Eine Verbindung zu einem anderen Gerät, die Nachrichten vollständig, in Reihenfolge und ohne Verlust liefert. Umgesetzt von `StreamTransport` (TCP, in der Nähe) und von den Verbindungen eines `MeshLink` (Game Center). |
| `CloudKeyValueStore` | `CreepSmashCore/CustomMapStore.swift` | Abstraktion des iCloud-Key-Value-Speichers, damit sich der Kartenspeicher ohne iCloud testen lässt. |

## 5.2 Ebene 2: CreepSmashCore

Begründung: Der Kern ist nach Änderungsgründen aufgeteilt. Regeln und Simulation ändern sich mit dem
Spieldesign und der Simulationsversion. Der Netzwerkteil ändert sich mit der Protokollversion. Die Karten
ändern sich mit dem Kartenformat. `Match` verbirgt vor der App, ob die Gegner lokale Bots oder andere
Geräte sind.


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
    mesh -. implementiert .-> tp
    game --> rules
    game --> gm
    bot --> game
    cm --> gm
    prog --> game
```

| Baustein | Dateien | Verantwortung |
|---|---|---|
| Game | `Game.swift`, `Entities.swift`, `IntMath.swift` | Hält den Zustand aller Spielfelder und rechnet in `step()` einen Tick: fällige Befehle ausführen, Türme und Creeps bewegen, angekommene Creeps weitergeben, Einkommen gutschreiben, Spielende prüfen. Die Reihenfolge in `step()` gehört zu den Regeln. |
| Regeln und Typen | `Rules.swift`, `TowerType.swift`, `CreepType.swift`, `Command.swift` | Werte aus dem Original (16 Creeps, 6 Türme mit bis zu 4 Stufen), Befehle der Spieler, Ereignisse und Gründe für Ablehnungen. |
| Bot | `Bot.swift` | Computergegner mit drei Stärken und Spielstilen, die je Spiel neu gezogen werden. Berechnet auf jedem Gerät dieselben Befehle, weil jedes Gerät denselben Startwert verwendet. |
| LocalMatch | `Match.swift` | Spiel auf einem Gerät: holt die Befehle der Bots, plant sie ein, zeichnet die Eingaben des Spielers für `SavedGame` auf. |
| NetworkMatch | `NetworkMatch.swift`, `NetworkMatch+Pause.swift`, `NetworkMatch+Players.swift`, `NetworkMatch+Rematch.swift`, `NetworkMatch+Handover.swift`, `RoundTripMeter.swift` | Lockstep-Spiel mit anderen Geräten: sendet Bündel, wartet auf die Bündel aller Menschen im Spiel, misst den Rundlauf, vergleicht Prüfsummen, behandelt Pause, Aufgabe und Host-Übergabe. |
| HostLobby, GuestLobby | `Lobby.swift` | Plätze vor dem Start. Der Host vergibt freie Plätze in der Reihenfolge, in der Gäste ankommen, gibt freie Plätze an Computer und schickt allen `welcome` mit dem `MatchSetup`. |
| NetMessage | `NetMessages.swift` | Alle Nachrichten zwischen Geräten, als JSON. Hier sind `protocolVersion` und `simulationVersion` definiert. |
| MeshLink, MeshHandover | `MeshLink.swift` | Macht aus einem Game-Center-Match, in dem jedes Gerät jedes andere erreicht, Punkt-zu-Punkt-`Transport`s. Bestimmt, welches Gerät die Runde eröffnet. Baut die Verbindungen für eine Host-Übergabe auf. |
| Karten | `GameMap.swift`, `BuiltInMaps.swift`, `CustomMap.swift`, `MapFile.swift`, `MapEditor.swift`, `MapTempo.swift`, `CustomMapStore.swift` | Weg und gesperrte Felder, die 14 eingebauten Karten, Format und Regeln eigener Karten, die Logik des Editors, das Speichern eigener Karten. Kartenbilder entstehen in `CreepSmashMapArt`. |
| SavedGame | `SavedGame.swift` | Setup und Eingaben eines Spiels gegen den Computer. Beim Fortsetzen werden sie nachgespielt. |
| Progress | `Progress.swift` | Statistik je Spiel, Auswertung der Abwehr, Bestenliste der schnellsten Siege, Erfolge. |

## 5.3 Ebene 2: CreepSmash-App

Begründung: Views zeigen Zustand an und geben Eingaben weiter. Selbst speichern sie nur kleine
Anzeigeeinstellungen, etwa den zuletzt gezeigten Reiter. `CreepSmashApp` erzeugt das `Match`,
`GameController` führt es aus. Die Spielersuche ist vom Spielbildschirm getrennt, weil sie mit dem
Spielstart endet. GameKit, Netz, Spieldaten und Ton haben je einen eigenen Typ. Die Views bleiben davon
frei. `AppServices.live` in `Services.swift` ist die Composition Root: Nur dort stehen die gemeinsamen
Instanzen (`.shared`) im Code. Views lesen die Dienste aus dem SwiftUI-Environment.
`GameController`, `Scorekeeper`, `OnlineRound` und `Matchmaker` bekommen sie über ihre Initialisierer als
kleine Protokolle (`RecordKeeping`, `GameCenterRounds`, `GameSounds`). Tests können so eigene übergeben.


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
    mp --> mmk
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
| `AppServices` | Erzeugt die Dienste einmal (Game Center, Rekorde, Ton, Musik, Weg zur Werkstatt, Karteneingang) und gibt sie an Views und Modelle weiter. Abschnitt 8.13. |
| `GameController`, `GameHUD` | Besitzt das `Match`. Bei jeder Bildwiederholung rechnet er so viele Ticks, wie fällig sind (höchstens 5 pro Bild), merkt sich Positionen für die Interpolation, gibt Ereignisse an Effekte und Ton weiter und speichert alle 30 s Spielzeit. `GameHUD` enthält die Werte für Kopfzeile und Bedienfeld und ändert sich höchstens einmal pro Tick. |
| `OnlineRound`, `ConnectionMonitor` | Die Online-Seite eines Spiels: Zustand und Ereignisse des `NetworkMatch`, gemeinsame Pause, Host-Übergabe, Revanche und die Texte bei Verbindungsproblemen. `ConnectionMonitor` meldet, auf wen das Spiel wartet und ob die Verbindung langsam ist. |
| `Scorekeeper` | Statistik während des Spiels und das gespeicherte Spiel für „Später weiterspielen“. Am Ende eines Spiels speichert er Rekorde, Erfolge und Einträge in den Bestenlisten. |
| `EffectStore` | Kurzlebige Anzeigeeffekte (Laserstrahlen, Explosionen, aufsteigende Zahlen, Zielen der Türme). Nicht Teil des Spielzustands. |
| `Matchmaker` | Ein Zustandsautomat für alle Wege in eine Runde: schnelles Spiel, Runde mit Code, Beitreten, Einladung über Game Center, zufällige Gegner, Party-Code. Erzeugt den Warteraum und schließlich das `NetworkMatch`. |
| `NearbyFinder`, `StreamTransport` | Bonjour-Anmeldung und -Suche, TCP-Verbindungen mit Nachrichten samt Längenangabe. |
| `GameCenter`, `GameCenterSession` | Anmeldung, Bestenlisten, Erfolge, Spielanfragen und Party-Codes. `GameCenterSession` wartet, bis alle Spieler eines `GKMatch` verbunden sind (höchstens 30 s). Dann übergibt sie das Match als `MeshLink`. |
| `ConnectionCheck` | Beobachtet die Netzverbindung und die Zeit im Hintergrund. Nach einem Verbindungsabbruch prüft er, ob dieses Gerät online war (siehe Abschnitt 6.4). |
| Speicher | Rekorde in `UserDefaults`, das gespeicherte Spiel und eigene Karten als Dateien in Application Support, Kartenbilder in Caches. |
