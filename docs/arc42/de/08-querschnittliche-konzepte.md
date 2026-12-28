# 8 Querschnittliche Konzepte

## 8.1 Fachliches Datenmodell

Eine Partie ist ein `Game` mit einem `PlayerBoard` je Spieler auf einer gemeinsamen `GameMap`. Spieler
ändern den Zustand nur über Befehle, die jeweils für einen Tick eingeplant sind.

```mermaid
classDiagram
    direction LR
    class Game {
        tick
        isFinished
        winner
        step()
        schedule(ScheduledCommand)
        checksum()
    }
    class Rules {
        startCredits
        incomeIntervalTicks
        inputDelayTicks
    }
    class GameMap {
        id
        path
        blocked
    }
    class PlayerBoard {
        name
        credits
        income
        lives
        sendMode
    }
    class Tower {
        kind
        level
        cell
        strategy
        activity
    }
    class Creep {
        type
        sender
        health
        speed
    }
    class Projectile {
        targetId
    }
    class ScheduledCommand {
        tick
        player
        sequence
    }
    class Command {
        <<enumeration>>
        buildTower
        upgradeTower
        sellTower
        setStrategy
        sendCreeps
        setSendMode
        surrender
    }

    Game "1" --> "1" Rules
    Game "1" --> "1" GameMap
    Game "1" *-- "2..4" PlayerBoard
    Game "1" o-- "*" ScheduledCommand : eingeplant
    ScheduledCommand --> Command
    PlayerBoard "1" *-- "*" Tower
    PlayerBoard "1" *-- "*" Creep : auf diesem Spielfeld
    Tower "1" *-- "*" Projectile : Raketen
    Creep --> PlayerBoard : Absender
```

| Element | Bedeutung | Code |
|---|---|---|
| `Game` | Die deterministische Simulation aller Spielfelder einer Partie | `Game.swift` |
| `Rules` | Werte, die nicht an einen Turm- oder Creep-Typ gebunden sind (Startwerte, Intervalle, Verzögerungen) | `Rules.swift` |
| `GameMap` | Wegpunkte und gesperrte Felder, für alle Spielfelder gleich | `GameMap.swift` |
| `PlayerBoard` | Zustand eines Spielers: Credits, Einkommen, Leben, Türme und die Creeps, die auf diesem Spielfeld laufen | `Entities.swift` |
| `Tower`, `Creep`, `Projectile` | Einheiten auf einem Spielfeld. Ihre Typen und Werte (`TowerKind`, `CreepType`) stammen aus dem Original. | `Entities.swift`, `TowerType.swift`, `CreepType.swift` |
| `ScheduledCommand`, `Command` | Eine Aktion eines Spielers mit dem Tick, in dem sie wirkt | `Command.swift` |

Begriffe: Glossar (Abschnitt 12). Warum alle Werte ganze Zahlen sind: Abschnitt 8.2.

## 8.2 Determinismus

Lockstep (ADR-2) verlangt, dass jedes Gerät aus denselben Eingaben dasselbe Spiel berechnet. Regeln im Kern:

- Nur ganze Zahlen. Positionen in Milli-Pixeln (1 px = 1000), Abstände mit der ganzzahligen Quadratwurzel
  `isqrt`. Winkel für die Anzeige berechnet die App, nie der Kern.
- `Game.step()` hat eine feste Reihenfolge: Befehle des Ticks (nach Spieler und laufender Nummer), Türme
  und Creeps Spielfeld für Spielfeld, Creeps am Ende des Wegs, Einkommen. Die Reihenfolge gehört zu den Regeln.
- Zufall: Computergegner nutzen `SplitMix` mit einem Startwert vom Host. Der Sendemodus „Zufall“ leitet
  den Empfänger aus dem Spielzustand ab. Nie der Zufallsgenerator des Systems.
- `Game.checksum()` (FNV-1a, 64 Bit) wird alle 20 Ticks verglichen.
- `NetMessage.simulationVersion` ändert sich bei jeder Änderung an Regeln oder Simulation. Gespeicherte
  Spiele einer anderen Simulationsversion werden verworfen. Nur Geräte mit derselben Protokollversion
  treffen sich.

```mermaid
flowchart LR
    setup[MatchSetup<br/>Karte, Regeln, Namen, Startwert] --> sim1[Game auf Gerät A]
    setup --> sim2[Game auf Gerät B]
    cmds[Befehle mit Tick] --> sim1
    cmds --> sim2
    sim1 --> h1[Prüfsumme A]
    sim2 --> h2[Prüfsumme B]
    h1 --> cmp{gleich?}
    h2 --> cmp
    cmp -- ja --> go[weiterspielen]
    cmp -- nein --> stop[desynced: Spiel hält auf allen Geräten an]
```

## 8.3 Prüfung externer Eingaben (Postels Gesetz)

Seit einem Absturz durch einen unerwarteten Wert von Game Center wird jeder Wert von außen vor der
Verwendung geprüft: andere Geräte, Bonjour-TXT-Einträge, Game Center, gespeicherte Dateien,
empfangene Kartendateien.

| Quelle | Prüfung |
|---|---|
| Nachrichten anderer Geräte | JSON-Dekodierung mit `try?`. Eine unbekannte Nachricht wird ignoriert. TCP-Nachrichten über 1 MB trennen die Verbindung. |
| Befehle anderer Geräte | `Game.schedule` ignoriert Befehle für unbekannte Spieler und für vergangene Ticks. `Game.execute` prüft Credits, Feld und Turmzustand und lehnt den Befehl auf jedem Gerät gleich ab. Von einem Gast nimmt `NetworkMatch.accept` nur Befehle für den eigenen Spieler an. Nur der Host darf einen anderen Spieler aufgeben lassen, zum Beispiel wenn dieser die Verbindung verloren hat. |
| Setup vom Host | `Rules.isPlausible` prüft jeden Wert gegen einen Bereich. Namen werden auf 24 Zeichen ohne Zeilenumbruch gekürzt (`MatchSetup.cleanName`). |
| Host-Übergabe | Pakete und Aufgabe-Ticks werden nur für Spieler dieses Spiels angenommen. |
| Rundlaufmessung | Pings außerhalb eines plausiblen Uhrenbereichs werden nicht beantwortet. Rundläufe außerhalb von 0 bis 30 s werden verworfen. |
| Werte von Game Center | Prozente und Punkte werden auf ihren Bereich begrenzt. |
| Kartendateien | Gelesen werden höchstens 64 KB. Eine Karte muss jede Regel von `CustomMap` erfüllen (Weg am Rand, 20 bis 120 Felder, höchstens 4 Sprünge …). Eine defekte Datei im Speicher wird übersprungen und protokolliert. |
| Karte einer Runde | `MatchMap.resolve` prüft den Kartentext wie eine empfangene Datei. Der Text muss außerdem die angekündigte `u:`-ID ergeben. Sonst verlässt der Gast die Runde (`invalidMap`, `mapMismatch`). |
| Gespeichertes Spiel |  Simulationsversion und plausible Regeln werden geprüft. Das Nachspielen muss mit allen Eingaben aufgehen. |

Die Robustheitstests (`RobustnessTests.swift`) schicken fehlerhafte Werte durch diese Prüfungen.

## 8.4 Pause, Verlassen und Verbindungsabbruch

Es gibt keinen Schiedsrichter. Der Host regelt alles, was nur einmal geregelt werden darf.

| Ereignis | Regel |
|---|---|
| Ein Spieler pausiert (auch durch Wechsel in den Hintergrund) | Pause auf allen Geräten. Nur wer pausiert hat, kann weitermachen. Dann ein Countdown von 3 s (1 s nach einer Pause unter 5 s). |
| Pause länger als 1 Minute | Der Host sendet `pauseExpired`. Wer pausiert hat, scheidet aus. |
| Zwei Spieler pausieren im selben Moment | Es zählt die Pause, die zuerst beim Host ankam. |
| Ein Gast verlässt das Spiel | Der Gast gibt im nächsten Bündel des Hosts auf. Die anderen spielen weiter. |
| Der Host verlässt das Spiel | Host-Übergabe (Abschnitt 6.5). |
| Verbindung zum letzten Gegner abgerissen | Game Center: Das Gerät, das online war, gewinnt (Abschnitt 6.4). In der Nähe: kein Sieger. |


Pause und Host-Übergabe sind Zustandsautomaten im Kern, ihre Übergänge reine Funktionen von Zustand und
Zeit (`NetworkMatch.Pause` in `NetworkMatch+Pause.swift`, `Migration` in
`NetworkMatch+Handover.swift`). `NetworkMatch` prüft nur, wer einen Übergang auslösen darf (z. B. legt nur
der Host fest, welche Pause zählt). `MatchStateTests` prüft jeden Übergang ohne Netz.

```mermaid
stateDiagram-v2
    [*] --> läuft
    läuft --> pausiert : pausiert
    pausiert --> Countdown : fortgesetzt (1 s nach einer Pause unter 5 s, sonst 3 s)
    pausiert --> Countdown : nach 60 s abgelaufen, wer pausiert hat, scheidet aus
    Countdown --> pausiert : erneut pausiert vom selben Spieler, die Pausenzeit läuft weiter
    Countdown --> läuft : Countdown vorbei
```

Übergabe: Der erste Kandidat wird Host, alle anderen seine Gäste. Erreicht ein Gast ihn nicht innerhalb
von 6 s oder bekommt er in 15 s keine Antwort, versucht er den nächsten. Der neue Host wartet höchstens
12 s auf die anderen. Kein Kandidat mehr übrig: Die Übergabe ist gescheitert.

## 8.5 Energieeffizienz

Gemessen auf einem echten iPhone mit Power Profiler und Time Profiler von Instruments, seit Runde 5 auch im
Simulator auf dem Mac (`tools/energy/mac.sh`: zwei Versionen im Wechsel, Instruktionen des App-Prozesses).
Ergebnisse: [`docs/energy.md`](../../energy.md). Fünf Regeln:

1. Erst messen, dann ändern. Die größte Einsparung in Runde 1 war unerwartet: 22 Knopfbeschriftungen
   wurden 20-mal pro Sekunde neu lokalisiert. Erst der Time Profiler zeigte das.
2. Am ganzen Gerät bewerten. 20 % weniger CPU der App waren im Spiel nur etwa 4 % weniger Leistung des
   iPhones. Display, Funk und Grundlast des Systems brauchen den größten Teil.
3. Bildrate senken, wo sich nichts schnell bewegt: Startbildschirm 30 statt 60 Bilder/s, Leerlauftakt
   in der Pause, Spielfelder im Stromsparmodus mit 30 Bildern/s.
4. Spielgefühl vor Energie. Ein Bündel alle 2 oder 4 Ticks sparte bis zu 61 % der WLAN-Bytes, aber das
      Spiel stockte ab und zu (alle 4 Ticks: in mehr als der Hälfte aller Sekunden). Deshalb ein Bündel je
   Tick (ADR-6).
5. Nur berechnen, was sich ändert. Views beobachten nur die Werte, die sie zeigen. Spielfelder zeichnen
   hinter dem Ergebnis nicht mehr, der Hintergrund des Startbildschirms pausiert unter der Einführung.
   Runde 5: 20 % weniger Instruktionen im Spiel, 98 % weniger auf dem Ergebnisbildschirm. `LiveScreenTests`
   und `BoardsAtRestTests` sichern, dass nichts stehen bleibt, was sich bewegen soll.

Die Auswertung nach dem Spiel bewertet jede Abwehr mit Abwehrquote, Auslastung und Abwehranteil.

## 8.6 Lokalisierung

- Englisch ist die Ausgangssprache, Deutsch die Übersetzung in `Localizable.xcstrings`.
- Eine Flagge auf dem Startbildschirm schaltet die Sprache um, Vorgabe ist die Gerätesprache. `L("…")` in
  `AppLanguage.swift` sucht einen Text.
- `tools/strings/normalize.swift` schreibt den Katalog in Xcodes Layout. Sonst schreibt Xcode nach einer
  Skriptänderung die ganze Datei um.

## 8.7 Versionen und Kompatibilität

| Nummer | Bedeutung | Beispiel |
|---|---|---|
| Major | 1 seit der Veröffentlichung im App Store | 1 |
| Minor M | `NetMessage.protocolVersion` − 7. Ändert sich, wenn das Netzwerkspiel bricht. Gleiche Minor-Version spielt immer zusammen. | Protokoll 9 = 1.2 |
| Patch P | Zählt die Commits innerhalb einer Minor-Version, beginnend bei 0 | 1.2.3 |
| Build B | Zählt alle Commits | 72 |

`./build.sh commit` setzt alle vier Nummern und versieht den ersten Commit einer Minor-Version mit einem
Tag. Game Center (`playerGroup`) und Bonjour (`CS<Protokoll>-…`) bringen nur dieselbe Protokollversion
zusammen. Trifft die App eine andere Version, zeigt sie, welche Seite neuer ist. Zum Aktualisieren fordert
sie nicht auf: Die neuere Version ist vielleicht noch nicht im App Store.

Seit Protokoll 9 (Version 1.2) nutzen Online-Spiele dieselben Computergegner wie Spiele auf einem Gerät
(Simulationsversion 10).

## 8.8 Funktionsschalter

`Features.swift` enthält Schalter für unfertige Funktionen. Ihre Einstiege erscheinen nur, wenn der
Schalter an ist.

| Schalter | Wert |
|---|---|
| `customMaps` | Seit Version 1.2 in allen Versionen an |
| `customMapCloudSync` | Aus, bis die iCloud-Capability eingerichtet ist |
| `onlinePresence` | An (Online-Anzeige über CloudKit) |
| `CSGameCenter` (Info.plist) | Schaltet Anmeldung, Bestenlisten, Erfolge und Online-Spiele ein |

## 8.9 Tests

| Ebene | Werkzeug | Inhalt |
|---|---|---|
| Unit- und Komponententests des Kerns | `swift test -c release` in `CreepSmashCore` (226 Tests, davon 6 für `CreepSmashMapArt`) | Regeln gegen Werte der Original-Karte „Blue“, Türme, Creeps, Bots, Warteraum, Lockstep mit simulierten Verbindungen, Zustände von Pause und Übergabe, Host-Übergabe, Kartenregeln, Editor, gespeicherte Spiele, Robustheit |
| Referenzspiele | `ReferenceGameTests` mit `ReferenceGames.json` | Ganze Spiele mit festen Eingaben. Verlauf und Prüfsummen dürfen sich innerhalb einer Simulationsversion nicht ändern. |
| Nachrichtenformat | `MessageFormatTests` mit `MessageFormat.json` | Das aufgezeichnete Format jeder Netzwerknachricht. Eine Änderung lässt einen Test scheitern und braucht eine neue Protokollversion. |
| App-Tests | `./build.sh uitest`: `CreepSmashTests`, `CreepSmashUITests` | 7 Bildschirm-Snapshots auf drei Gerätegrößen (iPhone 667 × 375 und 956 × 440 Punkte, iPad 1376 × 1032 Punkte), Unit-Tests von `GameHUD`, laufende Bildschirme pixelgenau verglichen (`LiveScreenTests`), ruhende Spielfelder, Ergebnisanzeige, Startszenarien, Revanche, den Game-Center-Regeln und der Spielauswertung mit Testdiensten (`TestServices`), 3 XCUITest-Abläufe |
| Online-Szenarien | `./build.sh scenario` | Simulatoren spielen Revanche, Pause, Pausenlimit, Verbindungsabbruch und einen Gast, der geht. Bildschirmfoto und Netzwerkprotokoll je Gerät. |
| Netzwerkspiele auf einem Mac | `./build.sh duo`, `play`, `quad`, `quad hostquit` | Zwei bis vier Simulatoren spielen mit Autopilot über Bonjour gegeneinander. Am Ende Bildschirmfotos. |
| Online-Spiele | TestFlight-Versionen mit `NETLOG=1` auf echten Geräten | Game Center läuft nur auf echten Geräten. Das Netzwerkprotokoll zeigt Wartezeit, Rundlauf, Eingabeverzögerung und Datenmenge pro Sekunde. |
| Energie | `tools/energy/measure.sh`, `online.sh` (iPhone), `mac.sh` (Simulator) | Jedes Mal dieselben Szenen. Auf dem Mac mit festem Startwert, fester Karte und Autopilot, nur mit `ENERGY` übersetzt. |

Lockstep-Tests verbinden mehrere `NetworkMatch`-Instanzen über Verbindungen im Speicher. Alle müssen dieselbe
Prüfsumme erreichen, auch nach einer Host-Übergabe.

## 8.10 Diagnose

Kein Server, also kein zentrales Log. Testversionen mit `NETLOG` schreiben je Ereignis und je Sekunde
Spielzeit eine Zeile in `Documents/netlog.txt`: Tick, Wartezeit, Vorlauf der Pakete der anderen, Host,
Rundlauf, Eingabeverzögerung, gesendete Nachrichten und Bytes. Tester schicken die Datei aus den Optionen.
App-Store-Versionen schreiben nichts.

## 8.11 Datenschutz

Keine personenbezogenen Daten, kein Tracking, kein eigenes Konto (Game Center meldet den Spieler an).
Serveranfragen außer Game Center:

| Anfrage | Zeitpunkt | Daten |
|---|---|---|
| Online-Anzeige (CloudKit) | Alle 30 s, solange die App geöffnet ist | Anonymer Eintrag: zufällige ID (bei jedem Start neu), Zeit, Protokollversion, Suche nach zufälligen Gegnern. Er wird beim Verlassen gelöscht. |
| Online-Prüfung (6.4) | Nach einem Verbindungsabbruch | Keine |
| Hinweis auf eine neue Version (`UpdateHint`, `itunes.apple.com`) | Höchstens einmal am Tag, nur in der App-Store-Version | Bundle-ID und Land |

`PrivacyInfo.xcprivacy` gibt `UserDefaults` und wegen der Online-Anzeige Produktinteraktion an (nicht mit dem
Spieler verknüpft, kein Tracking).

## 8.12 Erzeugte Assets

Grafiken, Töne, Musik und Karten stammen aus Skripten, nicht von Hand:

| Asset | Skript |
|---|---|
| 14 Karten (Bilder und `BuiltInMaps.swift`) | `tools/maps/generate.py`, `tools/maps/embed.py` |
| Sprites der Türme und Creeps | `tools/sprites/sprites.py` |
| Soundeffekte | `tools/sounds/sfx.py` |
| Musik | `tools/music/compose.py` |
| Logo und App-Icon | `tools/logo/logo.py`, `tools/logo/icon.py` |

So steht jedes Asset unter der MIT-Lizenz. Jede Änderung lässt sich wiederholen.

## 8.13 Dienste und Abhängigkeiten

Game Center, Rekorde, Ton, Musik, der Weg zur Kartenwerkstatt und der Eingang für empfangene Karten gibt
es einmal pro App. `AppServices.live` in `Services.swift` erzeugt sie. Nur dort steht `.shared`.
Ausnahmen: `OnlinePresence` wird direkt über `.shared` benutzt. Auch die Tonklassen in `SoundManager.swift`
greifen untereinander so zu.

| Nutzer | Wie er die Dienste bekommt |
|---|---|
| Views | Aus dem SwiftUI-Environment, das `CreepSmashApp` mit `.services(.live)` füllt |
| `GameController`, `Scorekeeper`, `OnlineRound`, `Matchmaker` | Über ihre Initialisierer, als kleine Protokolle: `RecordKeeping`, `GameCenterRounds`, `GameSounds` |
| Tests | `TestServices`: Rekorde im Speicher, kein Game Center, kein Ton. Hält fest, was das Spiel meldet, zur Prüfung im Test. |
| Vorschauen | Ton und Musik sind im Environment optional. Ohne sie bleibt eine Vorschau stumm. |

Jedes Protokoll enthält nur, was seine Nutzer brauchen. `GameCenterRounds` meldet zum Beispiel ein Spiel,
beendet eine Online-Runde und sucht Spieler, kennt aber keine Anmeldung.

## 8.14 Schichten, Prinzipien und Muster

Der Code folgt der Abhängigkeitsregel der Clean Architecture: Abhängigkeiten zeigen nur nach innen.

| Schicht | Inhalt | Darf nutzen |
|---|---|---|
| Domäne | `CreepSmashCore`: `Game`, Regeln, Bots, Lockstep, Karten | Foundation, CryptoKit |
| Anwendung | `Match`, `LocalMatch`, `NetworkMatch`, Warteraum | Domäne |
| Adapter | `CreepSmashMapArt`, Views, `GameController`, GameKit, Bonjour, Speicher | alles weiter innen |
| Zusammenbau | `AppServices.live` | alles |

Vereinfachung: Domäne und Anwendung liegen in einem Paket. Ports des Kerns, umgesetzt von der App:
`Transport`, `CloudKeyValueStore`. Ports innerhalb der App: `RecordKeeping`, `GameCenterRounds`, `GameSounds`.

| Prinzip oder Muster | Wo |
|---|---|
| Single Responsibility | Ein Änderungsgrund je Datei: `NetMessages`, `Lobby`, `NetworkMatch+Pause` …, `GameHUD`, `Scorekeeper` (11.3) |
| Interface Segregation | Kleine Dienst-Protokolle statt ganzer Klassen (8.13) |
| Dependency Inversion | Der Kern definiert `Transport`, die App setzt es um (ADR-4, ADR-5) |
| Composition Root, Dependency Injection | `AppServices.live`, Initialisierer, SwiftUI-Environment (ADR-11) |
| Command | `Command` mit Ausführungstick: Lockstep, gespeicherte Spiele, Wiederholungen (ADR-2, ADR-9) |
| Zustandsautomat | Pause, Host-Übergabe (8.4), `Matchmaker` |
| Strategy | `TargetStrategy` der Türme, Spielstile der Bots |
| Ereignisse | `Game.step()` sammelt `GameEvent`s in `game.events` für Ton und Effekte. Der Kern kennt keine Oberfläche. |
| Observer | `@Observable`-Modelle (`GameController`, `OnlineRound`, `GameCenter` …), Views zeichnen bei Änderung neu |
| Werttypen, reine Funktionen | `GameHUD`, `LaunchScenario`, Übergänge von `Pause.Phase`: ohne Gerät testbar |
| Golden Master | `ReferenceGames.json`, `MessageFormat.json` (8.9) |

CUPID-Eigenschaften:

| Eigenschaft | Wo |
|---|---|
| Composable | Kern ohne App nutzbar (Tests, Erweiterungen) |
| Unix-Philosophie | Kleine Typen mit einer Aufgabe, zum Beispiel `RoundTripMeter`, `ConnectionCheck` |
| Predictable | Deterministische Simulation, Prüfsummen, Referenzspiele |
| Idiomatic | Swift-Werttypen, SwiftUI, Observation, Swift-Paket |
| Domain-based | Namen aus dem Spiel: `Creep`, `Tower`, `PlayerBoard`, `sendMode` |
