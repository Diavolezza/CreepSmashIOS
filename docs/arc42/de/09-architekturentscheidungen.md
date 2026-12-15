# 9 Architekturentscheidungen

Jede Entscheidung ist als kurzer Architecture Decision Record (ADR) beschrieben, mit Kontext,
Entscheidung, Alternativen und Konsequenzen. Die Liste beginnt mit den Entscheidungen, die den meisten Code
prägen.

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

---

## ADR-1: Kein Server, ein Gerät ist der Host

Status: angenommen, 2026-10-05

**Kontext.** Das Original von 2008 hatte einen Java-Server mit Warteraum. Er legte für jede Aktion die
Spielrunde fest, in der sie ausgeführt wird, schickte sie an alle Clients und gab das Tempo vor. Der Betrieb
war mühsam: Jemand musste den Server patchen, neu starten und Fehler beheben. Die Studierenden, die ihn
gebaut hatten, waren nach dem Semester weg. Die Neuauflage hat einen Entwickler und soll über Jahre ohne
einen Dienst laufen.

**Entscheidung.** Es gibt keinen Server. Jedes Gerät berechnet das ganze Spiel. In jeder Runde ist ein
Gerät der Host (Gastgeber): das Gerät, das einlädt oder den Code erzeugt, sonst das mit der kleinsten ID.
Gäste verbinden sich nur mit dem Host (Stern). Der Host leitet die Bündel der Gäste weiter und regelt
alles, was nur einmal geregelt werden darf: wer nach einem Verbindungsabbruch oder einer zu langen Pause
ausscheidet und welche Pause zählt.

**Alternativen.**

| Alternative | Warum nicht |
|---|---|
| Eigener Server wie 2008 | Betrieb, Kosten, Updates und Absicherung, solange es das Spiel gibt |
| Gehostetes Backend (Firebase, PlayFab, Photon …) | Konten, Datenschutz und Abhängigkeit von einem Anbieter. Die App wäre nicht mehr frei von Datenerhebung. |
| Vollvermascht, jedes Gerät sendet an jedes | Einfachere Weiterleitung, aber keine Stelle, die Aufgabe und Pause regelt. Jede Regel bräuchte eine Einigung aller Geräte. |

**Konsequenzen.**

- (+) Keine Betriebskosten, kein Dienst, den jemand pflegen muss. Der App Store führt die App als App ohne
  Datenerhebung.
- (+) Computergegner erzeugen keinen Netzverkehr, weil jedes Gerät sie berechnet.
- (−) Der Host sendet mehr: mit zwei menschlichen Gästen 80 Nachrichten pro Sekunde statt 20.
- (−) Nachrichten zwischen Gästen brauchen zwei Wege. Die Eingabeverzögerung beruht bei drei oder vier
  Personen auf dem ganzen Rundlauf.
- (−) Verlässt der Host das Spiel, ist eine Übergabe nötig (ADR-7). Zerfällt das Netz in zwei Gruppen,
  entstehen zwei Spiele (Abschnitt 11).

## ADR-2: Lockstep statt Übertragung des Spielzustands

Status: angenommen, 2026-10-05

**Kontext.** Ein Spiel hat bis zu vier Spielfelder mit vielen Creeps, Türmen und Geschossen. Diesen Zustand
20-mal pro Sekunde zu senden, kostet Bandbreite und Energie. Schon das Original nutzte Lockstep, damals mit
Server.

**Entscheidung.** Übertragen werden nur Befehle, jeweils mit dem Tick, in dem sie wirken (aktueller Tick
plus Eingabeverzögerung). Ein Gerät rechnet Tick t erst, wenn es die Befehle aller Menschen im Spiel für t
hat. Jeder Befehl wird bei der Ausführung geprüft, auf jedem Gerät gleich.

**Alternativen.** Den Zustand senden (autoritativer Host): Die Nachrichten wären größer. Die Gäste
bräuchten Vorhersage und Korrektur für ein flüssiges Bild. Änderungen (Deltas) senden: aufwendig und immer
noch größer als Befehle.

**Konsequenzen.**

- (+) Kleine Nachrichten: etwa 740 Byte pro Sekunde und Richtung in einem echten Spiel.
- (+) Schummeln durch einen gefälschten Zustand ist nicht möglich. Ein ungültiger Befehl wird auf jedem
  Gerät verworfen.
- (−) Die Simulation muss auf allen Geräten bitgleich rechnen (ADR-3). Jede Änderung an ihr bricht die
  Kompatibilität (Abschnitt 8.7).
- (−) Das langsamste Gerät bestimmt das Tempo. Kommt ein Bündel zu spät, warten alle.

## ADR-3: Ganzzahlige Arithmetik im Spielkern

Status: angenommen, 2026-10-05

**Kontext.** Lockstep braucht auf jedem Gerät dasselbe Ergebnis. Gleitkommaergebnisse können sich zwischen
Compilern, Optimierungsstufen und Prozessoren unterscheiden, etwa durch Fused Multiply-Add.

**Entscheidung.** Der Kern rechnet nur mit ganzen Zahlen. Positionen sind in Milli-Pixeln angegeben,
Abstände nutzen eine ganzzahlige Quadratwurzel, Raketengeschwindigkeiten sind skalierte ganze Zahlen.
Winkel und Zeichnen berechnet die App.

**Alternativen.** `Double` mit strengen Regeln: über Compilerversionen hinweg schwer zu garantieren.
Festkomma-Bibliothek: eine zusätzliche Abhängigkeit für etwas, das einfaches `Int` schon leistet.

**Konsequenzen.**

- (+) Geräte mit verschiedenen Prozessoren (iPhone, iPad, Mac) berechnen dasselbe Spiel. Eine Abweichung
  würde die Prüfsumme alle 20 Ticks zeigen.
- (−) Formeln des Originals mit `double` (Abfall des Flächenschadens, Beschleunigung der Raketen) mussten
  neu geschrieben werden. Die Rundung muss in jeder Version gleich bleiben.

## ADR-4: Spielkern als Swift-Paket ohne Oberfläche

Status: angenommen, 2026-10-05

**Kontext.** Regeln, Simulation, Bots und Netzwerkprotokoll müssen sich ohne Gerät und ohne Simulator
testen lassen. Derselbe Code läuft in der App und in zwei App-Erweiterungen.

**Entscheidung.** Alles, was auf jedem Gerät gleich gerechnet werden muss, liegt im Swift-Paket
`CreepSmashCore`. Es importiert weder SwiftUI noch GameKit noch das Network-Framework. Die App liefert die
`Transport`-Implementierungen und die Oberfläche.

**Alternativen.** Die Dateien des Kerns direkt im App-Target: Der Compiler prüft dann nicht, ob der
Kern frei von Oberflächen- und Netzwerkcode bleibt. Die Tests brauchen einen Simulator. Ein
Xcode-Framework-Target: dieselbe Trennung, aber auch dann laufen die Tests nur über Xcode.

**Konsequenzen.**

- (+) `swift test` führt 214 Tests in wenigen Sekunden auf dem Mac aus. Netzwerkspiele mehrerer Geräte
  laufen in einem einzigen Test mit Verbindungen im Speicher.
- (+) Die Karten-Erweiterungen `MapPreview` und `MapThumbnail` verwenden das Lesen und Zeichnen der Karten
  mit.
- (−) Ohne Optimierung dauert das Nachspielen in den Tests etwa 13-mal so lange. `build.sh` testet deshalb
  mit `swift test -c release`.

## ADR-5: Game Center für das Online-Spiel, Bonjour in der Nähe

Status: angenommen, 2026-10-22

**Kontext.** Spieler müssen sich über das Internet finden, hinter Routern und Mobilfunknetzen, ohne einen
Server des Entwicklers.

**Entscheidung.** Das Online-Spiel nutzt Game Center: Einladungen, zufällige Gegner und Party-Codes
(iOS 26). Nachrichten laufen über `GKMatch` im Modus `.reliable`. Die Protokollversion ist die
`playerGroup`, deshalb treffen sich nur kompatible Geräte. Das Spiel in der Nähe nutzt Bonjour und TCP.
Beide Wege enden in derselben Schnittstelle `Transport`. Warteraum, Spiel und Übergabe sind deshalb
derselbe Code.

**Alternativen.** Epic Online Services oder Ähnliches: Konten und eine Datenschutzerklärung mit
Datenerhebung. WebRTC mit eigenem Signalisierungsserver: wieder ein Server. Modus `.unreliable` mit eigener
Wiederholung: Lockstep darf keinen Befehl verlieren, man würde also nachbauen, was `.reliable` schon
liefert.

**Konsequenzen.**

- (+) Anmeldung, NAT-Traversierung und Weiterleitung kosten nichts und brauchen keinen eigenen Code.
- (+) In Testspielen über 600 km lag der mittlere Rundlauf (Median) bei 74 bis 122 ms.
- (−) Nur Apple-Geräte. Android-Spieler könnten nicht mit iPhone-Spielern spielen.
- (−) Zufällige Gegner findet man nur, wenn sie im selben Moment suchen.
- (−) Game Center läuft nicht im Simulator. Jeder Online-Test braucht zwei Geräte und zwei Konten.

## ADR-6: Ein Bündel in jedem Tick

Status: angenommen, 2026-11-12

**Kontext.** Protokoll 7 sendete ein Paket pro Tick, auch leere. Ein Online-Spiel kostete etwa 13 % mehr
Akku als ein Spiel gegen den Computer, weil der WLAN-Funk kaum schlafen konnte. Ein Bündel nur alle paar
Ticks lässt den Funk länger schlafen.

**Entscheidung.** Jedes Gerät sendet in jedem Tick ein Bündel, 20 pro Sekunde. Protokoll 8 hat die Bündel
verkürzt (kurze JSON-Schlüssel, leere Felder weggelassen, Prüfsummen in den Bündeln). Die
Eingabeverzögerung richtet sich nach dem gemessenen Rundlauf, höchstens 8 Ticks.

**Alternativen (gemessen).**

| | jeder Tick (Protokoll 7) | alle 2 Ticks | alle 4 Ticks |
|---|---:|---:|---:|
| WLAN-Bytes in 2 Minuten | 1.139 KB | 774 KB | 445 KB |
| Mehrverbrauch Akku online | +13 % | +9 % | +5 % |
| Wartezeit des Spiels in 112 s | 0 | 1,0 s | 5,9 s |

**Konsequenzen.**

- (+) In der letzten Messung hat das Spiel kein einziges Mal gewartet. In echten Spielen über Game Center
  wartete jedes Gerät in 13 Minuten höchstens 0,25 s.
- (+) Mit den kürzeren Nachrichten sank der Mehrverbrauch online auf etwa 3 % (Einzelmessung).
- (−) Ein Teil der möglichen Energieeinsparung bleibt ungenutzt. Das Spielgefühl hat Vorrang vor der
  Energie (Qualitätsziel 1 vor 4).

## ADR-7: Host-Übergabe statt Ende der Runde

Status: angenommen, 2026-10-13

**Kontext.** Bei drei oder vier Personen kann der Host das Spiel verlassen, abstürzen oder das Netz
verlieren. Die Runde für alle zu beenden, würde die Spieler bestrafen, die noch da sind.

**Entscheidung.** Der Mensch mit der kleinsten Spielernummer in der Runde wird neuer Host. Jedes Gerät hält
die Pakete der letzten 200 Ticks und schickt sie an den neuen Host (`resync`). Der neue Host führt sie
zusammen und schickt die fehlenden Pakete zurück, dazu den Tick, in dem jeder abwesende Spieler aufgibt
(`resume`). Nach einem Countdown von 3 Sekunden geht es für alle vom selben Stand aus weiter.

**Alternativen.** Die Runde für alle beenden: einfach, aber ärgerlich in einem Spiel von 15 Minuten.
`chooseBestHostingPlayer` von GameKit: wählt einen Host nach Verbindungsqualität, löst aber nicht die
Übergabe des Zustands.

**Konsequenzen.**

- (+) Der Absturz eines Geräts beendet das Spiel für die anderen nicht.
- (−) Der aufwendigste Teil des Protokolls, mit Zeitgrenzen (6 s je Kandidat, 12 s für den neuen Host).
- (−) Zerfällt das Netz in zwei Gruppen, spielt jede Gruppe ihr eigenes Spiel weiter.

## ADR-8: Nach einem Verbindungsabbruch gewinnt das Gerät, das online ist

Status: angenommen, 2026-11-09

**Kontext.** Reißt die Verbindung zum letzten Gegner ohne Abmeldung ab, erkennt jedes Gerät nur, dass das
andere weg ist. Beide würden die Aufgabe des anderen werten, beide hätten gewonnen. Ein Spieler könnte
gewinnen, indem er das Netz abschaltet.

**Entscheidung.** In einer Game-Center-Runde prüft sich das Gerät selbst. Es darf in den letzten 60 s
keinen Netzausfall gehabt haben und nicht im Hintergrund gewesen sein. Eine Anfrage an eine Testseite bei
Apple muss gelingen. Trifft beides zu, gewinnt das Gerät. Sonst endet die Runde ohne Sieger. In einer
Runde in der Nähe gewinnt niemand. Ausnahme in jeder Art von Runde: Die Verbindung reißt während der Pause des Gegners ab (seine App ging in den Hintergrund). Dann ist er gegangen: Das Spiel geht hier sofort weiter, er selbst bekommt kein Ergebnis.

**Alternativen.** In jedem Fall gewinnt niemand: fair, aber wer geblieben ist, geht leer aus. Ein Server
als Schiedsrichter: durch ADR-1 ausgeschlossen.

**Konsequenzen.**

- (+) Wer das Netz abschaltet oder die App schließt, gewinnt nicht.
- (−) Eine Anfrage an `www.apple.com` nach einem Verbindungsabbruch. Sie überträgt keine Daten, ist aber
  eine Abhängigkeit.

## ADR-9: Gespeicherte Spiele enthalten Eingaben, keinen Zustand

Status: angenommen, 2026-10-09

**Kontext.** Ein Spiel gegen den Computer soll sich fortsetzen lassen, nachdem die App geschlossen wurde.
Der Zustand von vier Spielfeldern mit Bots, ihren Plänen und Spielstilen ist groß und ändert sich mit jeder
Version.

**Entscheidung.** Ein gespeichertes Spiel enthält das Setup (Karte, Regeln, Namen, Startwert,
Simulationsversion) und die Eingaben des Spielers mit ihren Ticks. Beim Fortsetzen wird das Spiel ab Tick 0
nachgespielt. Weil die Simulation deterministisch ist, berechnen die Bots dieselben Befehle wie zuvor.

**Alternativen.** Den ganzen Zustand mit `Codable` speichern: Jeder Typ des Kerns, auch die Pläne der
Bots, bräuchte ein über Versionen stabiles Dateiformat. Gar nicht speichern: Ein Spiel gegen den Computer
ginge verloren, sobald iOS die App im Hintergrund beendet.

**Konsequenzen.**

- (+) Kleine Dateien, keine Serialisierung des inneren Zustands der Bots.
- (+) Derselbe Mechanismus erlaubt exakte Wiederholungen in Tests.
- (−) Ein gespeichertes Spiel einer anderen Simulationsversion lässt sich nicht fortsetzen und wird
  verworfen.
- (−) Das Nachspielen eines langen Spiels braucht Zeit. `build.sh` baut deshalb auch Debug-Versionen der
  App mit Optimierung (`-O`).

## ADR-10: Alle Assets neu, unter der MIT-Lizenz

Status: angenommen, 2026-10-07

**Kontext.** Das Original steht unter der GPLv3. Die GPLv3 gilt als unvereinbar mit den Bedingungen des
App Store. Die zehn Autoren waren für eine Änderung der Lizenz nicht erreichbar.

**Entscheidung.** Vom Original wird nichts übernommen. Code, Grafiken, Töne, Musik und Karten sind neu.
Skripte in `tools/` erzeugen sie (Abschnitt 8.12). Die Neuauflage steht unter der MIT-Lizenz. Nur Regeln und Werte stammen aus dem Original. Die Tests verwenden die Wegpunkte der Original-Karte „Blue“, um die Regeln
zu prüfen.

**Konsequenzen.**

- (+) Die App darf in den App Store.
- (+) Jedes Asset lässt sich neu erzeugen und durch Ändern eines Skripts anpassen.
- (−) Das Aussehen weicht vom Original ab. Die Bedeutung der Farben (Turmstufe, Creeps, die sich nicht
  verlangsamen lassen) ist geblieben, damit Spieler des Originals die Einheiten wiedererkennen.

## ADR-11: Dienste über eine Composition Root

Status: angenommen, 2026-12-15

**Kontext.** Game Center, Rekorde, Ton und der Karteneingang gibt es einmal pro App. Bis Dezember 2026
griffen Views und Modelle über `.shared` darauf zu, wo immer sie sie brauchten. Tests der Spielauswertung
liefen nicht ohne das echte Game Center und den echten Rekord des Geräts.

**Entscheidung.** `AppServices.live` erzeugt die Dienste. Nur dort steht `.shared` im Code.
Views lesen sie aus dem SwiftUI-Environment. Modelle bekommen sie über ihre Initialisierer als kleine
Protokolle (`RecordKeeping`, `GameCenterRounds`, `GameSounds`). Einzelheiten in Abschnitt 8.13.

**Alternativen.** Die Singletons behalten: am wenigsten Code, aber keine Tests der Modelle ohne
Nebenwirkungen. Ein Framework für Dependency Injection: mehr, als eine App mit sechs Diensten braucht.
Dazu käme eine weitere Abhängigkeit.

**Konsequenzen.**

- (+) `GameController`, `Scorekeeper`, `OnlineRound` und `Matchmaker` lassen sich mit `TestServices` testen.
- (+) Welches Modell welchen Dienst nutzt, steht in seinem Initialisierer.
- (−) Ein neuer Dienst braucht einen Eintrag in `AppServices` und für Views in `.services(_:)`.
