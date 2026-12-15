# 10 Qualitätsanforderungen

## 10.1 Übersicht der Qualitätsanforderungen

Der Baum verfeinert die Qualitätsziele aus Abschnitt 1.2. Die Kategorien sind die der ISO/IEC 25010. Jedes
Blatt ist ein Szenario in Abschnitt 10.2.

```mermaid
flowchart LR
    q((Qualität))

    q --> perf[Effizienz]
    perf --> p1[Q1 Reaktion auf einen Tipp]
    perf --> p2[Q2 Kein Stocken im Online-Spiel]
    perf --> p3[Q3 Energie eines Spiels]
    perf --> p4[Q4 Energie eines Online-Spiels]
    perf --> p5[Q5 Energie des Startbildschirms]

    q --> rel[Zuverlässigkeit]
    rel --> r1[Q6 Fehlerhafte Nachricht]
    rel --> r2[Q7 Geräte rechnen verschieden]
    rel --> r3[Q8 Host verlässt das Spiel]
    rel --> r4[Q9 Gegner verliert das Netz]

    q --> comp[Kompatibilität]
    comp --> c1[Q10 Verschiedene App-Versionen]

    q --> maint[Wartbarkeit]
    maint --> m1[Q11 Regelwert ändern]
    maint --> m2[Q12 Netzwerkspiel ohne Geräte testen]

    q --> port[Übertragbarkeit]
    port --> o1[Q13 Dieselbe App auf iPhone, iPad, Mac]

    q --> sec[Sicherheit und Datenschutz]
    sec --> s1[Q14 Keine Datenerhebung]
    sec --> s2[Q15 Schummeln durch Befehle]

    q --> ops[Betrieb]
    ops --> op1[Q16 Jahre ohne Wartung]
```

## 10.2 Qualitätsszenarien

Jedes Szenario beschreibt einen Auslöser in einer Umgebung und die erwartete Reaktion. Der Zielwert ist das
Maß, das die Reaktion erfüllen muss. Die Spalte Nachweis zeigt, wie das Szenario geprüft wurde: ein
Messwert mit Quelle, ein Test oder ein Mechanismus im Code. Die Zielwerte für Leistung und Energie (Q1 bis
Q5) sind aus den Messungen in [`docs/energy.md`](../../energy.md) abgeleitet.

| ID | Auslöser und Umgebung | Erwartete Reaktion | Zielwert | Nachweis |
|---|---|---|---|---|
| Q1 | Ein Spieler tippt in einem Online-Spiel über Game Center auf „Creep schicken“. | Der Creep erscheint nach der Eingabeverzögerung auf allen Geräten. | höchstens 0,4 s (8 Ticks) | 0,2 bis 0,25 s (4 bis 5 Ticks) in echten Spielen, energy.md Runde 4 |
| Q2 | Ein Online-Spiel von 13 Minuten mit zwei oder drei Personen über Game Center, WLAN, Geräte in verschiedenen Orten. | Das Spiel läuft ohne spürbares Stocken. | weniger als 1 s Wartezeit je Gerät und Spiel | höchstens 0,25 s je Gerät |
| Q3 | Ein Spiel gegen einen Computer, 90 s, auf einem iPhone 17 Pro. | Die App lässt den größten Teil der CPU frei. | höchstens 25 % CPU | 23,8 %, energy.md Runde 1 |
| Q4 | Dasselbe Spiel online gegen ein anderes Gerät über WLAN, 120 s. | Ein Online-Spiel kostet nur wenig mehr Akku als ein Spiel gegen den Computer. | höchstens 10 % mehr Akku für das ganze iPhone | etwa 3 % mehr (Einzelmessung), energy.md Runde 4 |
| Q5 | Der Startbildschirm ist 60 s offen. | Das Menü braucht kaum CPU. | höchstens 3 % CPU | 2,1 %, energy.md Runde 1 |
| Q6 | Ein Gerät empfängt eine Nachricht, die sich nicht dekodieren lässt, eine TCP-Nachricht über 1 MB oder ein Setup mit unplausiblen Werten. | Die Nachricht wird ignoriert oder die Verbindung getrennt. | kein Absturz | `RobustnessTests` |
| Q7 | Zwei Geräte berechnen verschiedene Zustände (ein Fehler). | Das Spiel hält auf allen Geräten mit einer Meldung an. | erkannt innerhalb von 1 s (20 Ticks) | `NetworkTests` |
| Q8 | Der Host verlässt ein Spiel mit drei Personen. | Die beiden anderen spielen nach einem Countdown vom selben Stand aus weiter. | innerhalb von 15 s | `NetworkTests`, `./build.sh quad hostquit` |
| Q9 | Der letzte Gegner schaltet in einer Game-Center-Runde das Netz ab. | Das Gerät, das online geblieben ist, gewinnt. | das Gerät ohne Netz gewinnt nie | `ConnectionCheck`, seit Version 1.0.9 |
| Q10 | Ein Gerät mit App 1.1 sucht ein Spiel, gleichzeitig sucht ein Gerät mit 1.2. | Die Geräte verbinden sich nicht. In einem Spiel in der Nähe sagt die App dem Spieler, welches Gerät ein Update braucht. | keine Verbindung zwischen verschiedenen Protokollversionen | Bonjour-Dienstname und `playerGroup` |
| Q11 | Der Entwickler ändert das Einkommensintervall. | Ein Wert in `Rules.swift` ändert sich. Der Entwickler erhöht Simulations- und Protokollversion und trägt die Änderung in `docs/SPEC.md` ein. | eine Code-Datei geändert | umgesetzt für 15 s, 10 s und 8 s |
| Q12 | Der Entwickler ändert das Lockstep-Protokoll. | Automatische Tests prüfen Spiele von zwei bis vier Geräten, auch mit Host-Übergabe. | läuft in Sekunden auf dem Mac, ohne Gerät | 187 Kern-Tests (`swift test`), `./build.sh quad` |
| Q13 | Die App wird veröffentlicht. | Derselbe Build läuft auf iPhone, iPad und Mac. | kein eigener Code für den Mac | ein Target, „Designed for iPad“ auf dem Mac |
| Q14 | Apple prüft die Datenschutzangaben. | Es werden keine Daten erhoben, es gibt kein Tracking. | Angabe „Keine Daten erfasst“ | Eintrag im App Store |
| Q15 | Eine veränderte App sendet einen Befehl, einen Turm ohne genug Credits zu bauen. | Jedes Gerät lehnt den Befehl im selben Tick ab. | Spielzustand auf allen Geräten gleich | Prüfungen in `Game.execute` |
| Q16 | Ein Jahr lang arbeitet niemand an der App. | Online-Spiele funktionieren weiter. | kein Server, der ablaufen könnte | hängt nur von Game Center ab (Abschnitt 11) |
