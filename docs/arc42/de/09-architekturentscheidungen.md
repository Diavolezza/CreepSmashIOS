# 9 Architekturentscheidungen

Kurze ADRs: Kontext, Entscheidung, Alternativen, Konsequenzen. Geordnet danach, wie viel Code sie prägen.

| ADR | Entscheidung | Status | Datum |
|---|---|---|---|
| [ADR-1](#adr-1-kein-server-ein-gerät-ist-der-host) | Kein Server, ein Gerät ist der Host | angenommen | 2026-10-05 |
| [ADR-2](#adr-2-lockstep-statt-übertragung-des-spielzustands) | Lockstep statt Übertragung des Spielzustands | angenommen | 2026-10-05 |
| [ADR-3](#adr-3-ganzzahlige-arithmetik-im-spielkern) | Ganzzahlige Arithmetik im Spielkern | angenommen | 2026-10-05 |
| [ADR-4](#adr-4-spielkern-als-swift-paket-ohne-oberfläche) | Spielkern als Swift-Paket ohne Oberfläche | angenommen | 2026-10-05 |
| [ADR-5](#adr-5-game-center-für-das-online-spiel-bonjour-in-der-nähe) | Game Center für das Online-Spiel, Bonjour in der Nähe | angenommen | 2026-10-22 |
| [ADR-6](#adr-6-ein-bündel-in-jedem-tick) | Ein Bündel in jedem Tick | angenommen | 2026-11-12 |
| [ADR-7](#adr-7-host-übergabe-statt-ende-der-runde) | Host-Übergabe statt Ende der Runde | angenommen | 2026-10-13 |
| [ADR-8](#adr-8-nach-einem-verbindungsabbruch-gewinnt-das-gerät-das-online-ist) | Nach einem Verbindungsabbruch gewinnt das Gerät, das online ist | angenommen | 2026-11-09 |
| [ADR-9](#adr-9-gespeicherte-spiele-enthalten-eingaben-keinen-zustand) | Gespeicherte Spiele enthalten Eingaben, keinen Zustand | angenommen | 2026-10-09 |
| [ADR-10](#adr-10-alle-assets-neu-unter-der-mit-lizenz) | Alle Assets neu, unter der MIT-Lizenz | angenommen | 2026-10-07 |
| [ADR-11](#adr-11-dienste-über-eine-composition-root) | Dienste über eine Composition Root | angenommen | 2026-12-15 |
| [ADR-12](#adr-12-online-anzeige-über-cloudkit) | Online-Anzeige über CloudKit | angenommen | 2026-12-16 |

---

## ADR-1: Kein Server, ein Gerät ist der Host

Status: angenommen, 2026-10-05

**Kontext.** Das Original von 2008 hatte einen Java-Server mit Warteraum. Er legte für jede Aktion die
Spielrunde fest, schickte sie an alle Clients und gab das Tempo vor. Jemand musste ihn patchen, neu starten
und reparieren. Die Studierenden, die ihn gebaut hatten, waren nach dem Semester weg. Die Neuauflage hat
einen Entwickler und muss über Jahre ohne Dienst laufen.

**Entscheidung.** Kein Server. Jedes Gerät berechnet das ganze Spiel. Ein Gerät je Runde ist der Host
(Gastgeber): das Gerät, das einlädt oder den Code erzeugt, sonst die kleinste ID. Gäste verbinden sich nur
mit dem Host (Stern). Der Host leitet die Bündel der Gäste weiter und regelt, was nur einmal geregelt werden
darf: wer nach Verbindungsabbruch oder zu langer Pause ausscheidet, welche Pause zählt.

**Alternativen.**

| Alternative | Warum nicht |
|---|---|
| Eigener Server wie 2008 | Betrieb, Kosten, Updates, Absicherung, solange es das Spiel gibt |
| Gehostetes Backend (Firebase, PlayFab, Photon …) | Konten, Datenschutz, Abhängigkeit von einem Anbieter. Nicht mehr frei von Datenerhebung. |
| Vollständiges Netz | Einfacheres Weiterleiten, aber niemand regelt Aufgabe und Pause. Jede Regel bräuchte die Einigung aller Geräte. |

**Konsequenzen.**

- (+) Keine Betriebskosten, kein Dienst. App Store: keine Daten erhoben.
- (+) Computergegner erzeugen keinen Verkehr: Jedes Gerät berechnet sie.
- (−) Der Host sendet mehr: 80 Nachrichten pro Sekunde mit zwei menschlichen Gästen statt 20.
- (−) Von Gast zu Gast geht es über zwei Stationen. Bei drei oder vier Personen richtet sich die
  Eingabeverzögerung nach dem vollen Rundlauf.
- (−) Geht der Host, braucht es eine Übergabe (ADR-7). Ein geteiltes Netz führt zu zwei Spielen
  (Abschnitt 11).

## ADR-2: Lockstep statt Übertragung des Spielzustands

Status: angenommen, 2026-10-05

**Kontext.** Bis zu vier Spielfelder mit vielen Creeps, Türmen und Geschossen. Diesen Zustand 20-mal pro
Sekunde zu senden kostet Bandbreite und Energie. Schon das Original nutzte Lockstep mit Server.

**Entscheidung.** Gesendet werden nur Befehle, jeweils mit dem Tick, in dem sie wirken (aktueller Tick plus
Eingabeverzögerung). Ein Gerät rechnet Tick t erst mit den Befehlen aller Personen im Spiel für t. Jeder
Befehl wird bei der Ausführung geprüft, auf jedem Gerät gleich.

**Alternativen.** Zustand senden (autoritativer Host): größere Nachrichten, Gäste brauchen Vorhersage und
Korrektur. Deltas senden: aufwendig und immer noch größer als Befehle.

**Konsequenzen.**

- (+) Kleine Nachrichten: etwa 740 Byte pro Sekunde und Richtung in einem echten Spiel.
- (+) Kein Betrug durch einen falschen Zustand. Ein ungültiger Befehl fällt auf jedem Gerät weg.
  Was eine veränderte App trotzdem kann, steht in Abschnitt 11 (R9).
- (−) Die Simulation muss überall bitgleich rechnen (ADR-3). Jede Änderung daran bricht die Kompatibilität
  (Abschnitt 8.7).
- (−) Das langsamste Gerät gibt das Tempo vor. Ein verspätetes Bündel lässt alle warten.

## ADR-3: Ganzzahlige Arithmetik im Spielkern

Status: angenommen, 2026-10-05

**Kontext.** Lockstep braucht auf jedem Gerät dasselbe Ergebnis. Gleitkomma kann sich zwischen Compilern,
Optimierungsstufen und Prozessoren unterscheiden (Fused Multiply-Add).

**Entscheidung.** Der Kern rechnet nur mit ganzen Zahlen: Positionen in Milli-Pixeln, eine ganzzahlige
Quadratwurzel, Raketengeschwindigkeiten als skalierte ganze Zahlen. Winkel und Zeichnen rechnet die App.

**Alternativen.** `Double` mit strengen Regeln: über Compilerversionen kaum zu garantieren.
Festkomma-Bibliothek: eine zusätzliche Abhängigkeit für das, was `Int` schon kann.

**Konsequenzen.**

- (+) iPhone, iPad und Mac berechnen dasselbe Spiel. Die Prüfsumme alle 20 Ticks würde eine Abweichung
  zeigen.
- (−) Formeln des Originals mit `double` (Abfall des Flächenschadens, Beschleunigung der Raketen) mussten
  neu geschrieben werden. Die Rundung muss in jeder Version gleich bleiben.

## ADR-4: Spielkern als Swift-Paket ohne Oberfläche

Status: angenommen, 2026-10-05

**Kontext.** Regeln, Simulation, Bots und Netzwerkprotokoll müssen ohne Gerät und Simulator testbar sein.
Derselbe Code läuft in der App und in zwei App-Erweiterungen.

**Entscheidung.** Alles, was auf jedem Gerät gleich gerechnet werden muss, liegt im Swift-Paket
`CreepSmashCore`. Kein SwiftUI, GameKit oder Network-Framework darin. Die App liefert die
`Transport`-Implementierungen und die Oberfläche.

**Alternativen.** Kerndateien im App-Target: keine Compilerprüfung, dass der Kern frei von Oberflächen- und
Netzwerkcode bleibt. Tests brauchen einen Simulator. Xcode-Framework-Target: dieselbe Trennung, aber Tests
nur über Xcode.

**Konsequenzen.**

- (+) `swift test` führt 226 Tests in Sekunden auf dem Mac aus. Netzwerkspiele mehrerer Geräte laufen in
  einem Test mit Verbindungen im Speicher.
- (+) Die Erweiterungen `MapPreview` und `MapThumbnail` nutzen Lesen und Zeichnen der Karten mit.
- (−) Ohne Optimierung dauert das Nachspielen in den Tests etwa 13-mal so lange. `build.sh` testet mit
  `swift test -c release`.

## ADR-5: Game Center für das Online-Spiel, Bonjour in der Nähe

Status: angenommen, 2026-10-22

**Kontext.** Spieler müssen sich über das Internet finden, hinter Routern und Mobilfunknetzen, ohne Server
des Entwicklers.

**Entscheidung.** Online: Game Center mit Einladungen, zufälligen Gegnern und Party-Codes (iOS 26).
Nachrichten über `GKMatch` im Modus `.reliable`. Die Protokollversion ist die `playerGroup`, so treffen sich
nur kompatible Geräte. In der Nähe: Bonjour und TCP. Beide Wege enden in derselben Schnittstelle
`Transport`. Warteraum, Spiel und Übergabe sind daher derselbe Code.

**Alternativen.** Epic Online Services o. Ä.: Konten, Datenschutzerklärung mit Datenerhebung. WebRTC mit
eigenem Signaling: wieder ein Server. `.unreliable` mit eigener Neuübertragung: Lockstep darf keinen Befehl
verlieren, das wäre ein Nachbau von `.reliable`.

**Konsequenzen.**

- (+) Anmeldung, NAT-Traversal und Weiterleitung kostenlos und ohne eigenen Code.
- (+) Testspiele über 600 km: Median des Rundlaufs 74 bis 122 ms.
- (−) Nur Apple-Geräte. Kein gemeinsames Spiel mit Android.
- (−) Zufällige Gegner findet nur, wer im selben Moment sucht.
- (−) Kein Game Center im Simulator. Jeder Online-Test braucht zwei Geräte und zwei Konten.

## ADR-6: Ein Bündel in jedem Tick

Status: angenommen, 2026-11-12

**Kontext.** Protokoll 7 sendete in jedem Tick ein Paket, auch leere. Online kostete etwa 13 % mehr Akku als
ein Spiel gegen den Computer: Der WLAN-Funk kam kaum zum Schlafen. Bündel nur alle paar Ticks ließen ihn
länger schlafen.

**Entscheidung.** Ein Bündel in jedem Tick, 20 pro Sekunde. Protokoll 8 machte die Bündel kürzer: kurze
JSON-Schlüssel, leere Felder weggelassen, Prüfsummen im Bündel. Die Eingabeverzögerung folgt dem gemessenen
Rundlauf, höchstens 8 Ticks.

**Alternativen (gemessen).**

| | jeder Tick (Protokoll 7) | alle 2 Ticks | alle 4 Ticks |
|---|---:|---:|---:|
| WLAN-Bytes in 2 Minuten | 1.139 KB | 774 KB | 445 KB |
| Mehr Akku für online | +13 % | +9 % | +5 % |
| Wartezeit des Spiels in 112 s | 0 | 1,0 s | 5,9 s |

**Konsequenzen.**

- (+) Kein Warten in der letzten Messung. Echte Spiele über Game Center: Jedes Gerät wartete in 13 Minuten
  höchstens 0,25 s.
- (+) Kürzere Nachrichten: Mehrverbrauch online nur noch etwa 3 % (Einzelmessung).
- (−) Ein Teil der möglichen Ersparnis entfällt. Spielgefühl vor Energie (Qualitätsziel 1 vor 4).

## ADR-7: Host-Übergabe statt Ende der Runde

Status: angenommen, 2026-10-13

**Kontext.** Bei drei oder vier Personen kann der Host gehen, abstürzen oder das Netz verlieren. Die Runde
zu beenden, bestrafte alle, die noch da sind.

**Entscheidung.** Die niedrigste Spielernummer in der Runde wird Host. Jedes Gerät hält die Pakete der
letzten 200 Ticks und schickt sie an den neuen Host (`resync`). Er führt sie zusammen und schickt die
fehlenden Pakete zurück, dazu den Tick, in dem jeder fehlende Spieler aufgibt (`resume`). Nach 3 Sekunden
Countdown spielen alle vom selben Zustand weiter.

**Alternativen.** Runde für alle beenden: einfach, aber ärgerlich in einem 15-Minuten-Spiel. GameKits
`chooseBestHostingPlayer`: wählt einen Host, überträgt aber keinen Zustand.

**Konsequenzen.**

- (+) Ein abgestürztes Gerät beendet das Spiel der anderen nicht.
- (−) Der aufwendigste Teil des Protokolls, mit Zeitgrenzen (6 s je Kandidat, 12 s für den neuen Host).
- (−) Ein geteiltes Netz führt zu zwei Spielen.

## ADR-8: Nach einem Verbindungsabbruch gewinnt das Gerät, das online ist

Status: angenommen, 2026-11-09

**Kontext.** Reißt die Verbindung zum letzten Gegner ohne Abschied ab, erkennt jedes Gerät nur, dass der
andere weg ist. Beide würden die Aufgabe des anderen zählen und gewinnen. Netz ausschalten hieße gewinnen.

**Entscheidung.** In einer Game-Center-Runde prüft sich das Gerät selbst: kein Netzausfall und keine Zeit im
Hintergrund in den letzten 60 s, dazu eine erfolgreiche Anfrage an eine Testseite von Apple. Dann gewinnt
es, sonst niemand. In der Nähe gewinnt niemand.
Ausnahme in jeder Art von Runde: Die Verbindung reißt während der Pause des Gegners ab (seine App ging in
den Hintergrund). Dann ist er gegangen: Das Spiel geht hier sofort weiter, er selbst bekommt kein Ergebnis.

**Alternativen.** Nie einen Sieger: fair, aber wer blieb, bekommt nichts. Ein Server als Schiedsrichter:
durch ADR-1 ausgeschlossen.

**Konsequenzen.**

- (+) Netz ausschalten oder App schließen gewinnt nicht.
- (−) Eine Anfrage an `www.apple.com` nach einem Verbindungsabbruch. Keine Daten gesendet, aber eine
  Abhängigkeit.

## ADR-9: Gespeicherte Spiele enthalten Eingaben, keinen Zustand

Status: angenommen, 2026-10-09

**Kontext.** Ein Spiel gegen den Computer muss das Schließen der App überstehen. Der Zustand von vier
Spielfeldern mit Bots, ihren Plänen und Stilen ist groß und ändert sich mit jeder Version.

**Entscheidung.** Ein gespeichertes Spiel enthält das Setup (Karte, Regeln, Namen, Startwert,
Simulationsversion) und die Eingaben des Spielers mit Ticks. Fortsetzen spielt ab Tick 0 nach. Die
Simulation ist deterministisch, die Bots berechnen also dieselben Befehle wieder.

**Alternativen.** Ganzer Zustand mit `Codable`: Jeder Kerntyp, auch die Pläne der Bots, bräuchte ein über
Versionen stabiles Dateiformat. Nicht speichern: Das Spiel ist weg, sobald iOS die App im Hintergrund
beendet.

**Konsequenzen.**

- (+) Kleine Dateien, keine Serialisierung von Bot-Interna.
- (+) Derselbe Mechanismus liefert exakte Wiederholungen in Tests.
- (−) Ein gespeichertes Spiel einer anderen Simulationsversion wird verworfen.
- (−) Das Nachspielen eines langen Spiels dauert. `build.sh` baut Debug-Versionen mit `-O`.

## ADR-10: Alle Assets neu, unter der MIT-Lizenz

Status: angenommen, 2026-10-07

**Kontext.** Das Original steht unter der GPLv3, die als unvereinbar mit den App-Store-Bedingungen gilt. Die
zehn Autoren waren für eine Änderung der Lizenz nicht erreichbar.

**Entscheidung.** Nichts vom Original wird übernommen. Code, Grafiken, Töne, Musik und Karten sind neu,
erzeugt von Skripten in `tools/` (Abschnitt 8.12). Die Neuauflage steht unter der MIT-Lizenz. Nur Regeln und
Werte stammen aus dem Original. Die Tests prüfen die Regeln mit den Wegpunkten der Original-Karte „Blue“.

**Konsequenzen.**

- (+) Die App darf in den App Store.
- (+) Jedes Asset lässt sich über sein Skript ändern.
- (−) Die Optik weicht vom Original ab. Die Bedeutung der Farben (Turmstufe, nicht verlangsambare Creeps)
  blieb, damit Spieler des Originals die Einheiten erkennen.

## ADR-11: Dienste über eine Composition Root

Status: angenommen, 2026-12-15

**Kontext.** Game Center, Rekorde, Ton und der Karteneingang gibt es einmal pro App. Bis Dezember 2026
griffen Views und Modelle über `.shared` darauf zu. Tests der Spielauswertung brauchten das echte Game
Center und den echten Rekord des Geräts.

**Entscheidung.** `AppServices.live` erzeugt die Dienste. Nur dort steht `.shared` im Code. Views lesen sie
aus dem SwiftUI-Environment. Modelle bekommen sie über ihre Initialisierer als kleine Protokolle
(`RecordKeeping`, `GameCenterRounds`, `GameSounds`). Einzelheiten in Abschnitt 8.13.

**Alternativen.** Singletons behalten: am wenigsten Code, aber keine Tests ohne Nebenwirkungen. Ein
DI-Framework: zu viel für sechs Dienste. Dazu käme eine weitere Abhängigkeit.

**Konsequenzen.**

- (+) `GameController`, `Scorekeeper`, `OnlineRound` und `Matchmaker` sind mit `TestServices` testbar.
- (+) Der Initialisierer eines Modells zeigt, welche Dienste es nutzt.
- (−) Ein neuer Dienst braucht einen Eintrag in `AppServices` und für Views in `.services(_:)`.

## ADR-12: Online-Anzeige über CloudKit

Status: angenommen, 2026-12-16

**Kontext.** Zufällige Gegner finden sich selten (R4). Vor einer Suche weiß ein Spieler nicht, ob
überhaupt jemand online ist. Über Game Center erfährt eine App nicht, wer angemeldet ist. Ein eigener Server
scheidet aus (ADR-1).

**Entscheidung.** Jede geöffnete App hält einen anonymen `Presence`-Eintrag in der öffentlichen
CloudKit-Datenbank der App: zufällige ID, Zeit, Protokollversion, ob sie sucht. Erneuert alle 30 s,
gelöscht beim Verlassen. Die Mehrspielerseite zählt Einträge derselben Protokollversion aus den letzten
90 s (Abschnitt 3.2).

**Alternativen.** Die Abfrage laufender Suchen in Game Center: zeigt niemanden, der nur online ist. Die
eigene Suche zählte mit. Noch am selben Tag ersetzt. Ein eigener Server: widerspricht ADR-1. Keine
Anzeige: Spieler suchen weiter, ohne zu wissen, ob jemand da ist.

**Konsequenzen.**

- (+) Apple betreibt die Datenbank. Nichts zu betreiben.
- (+) Die Anzeige folgt einer Suche innerhalb von Sekunden.
- (−) Datenschutzangabe „Nicht mit dir verknüpfte Daten“: Produktinteraktion (Q14, Abschnitt 8.11).
- (−) Geräte ohne iCloud-Konto zählen nicht. Eine abgestürzte App zählt bis zu 90 s weiter.
- (−) Das Schema wird einmal in der CloudKit-Konsole eingerichtet (Abschnitt 7.1).
