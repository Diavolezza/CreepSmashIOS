# 10 Qualitätsanforderungen

## 10.1 Übersicht der Qualitätsanforderungen

Die Tabelle verfeinert die Qualitätsziele aus Abschnitt 1.2. Die Merkmale sind die der ISO/IEC 25010. Die
Szenarien stehen in Abschnitt 10.2.

| Merkmal | Qualitätsziel (Abschnitt 1.2) | Anforderung | Szenarien |
|---|---|---|---|
| Effizienz | 1 Spielgefühl | Tipps wirken schnell, Online-Spiele hängen nicht. | Q1, Q2 |
| Effizienz | 4 Energieeffizienz | Wenig CPU und Akku in Menüs, im Spiel und online. | Q3, Q4, Q5 |
| Zuverlässigkeit | 2 Fehlertoleranz | Fehlerhafte oder feindliche Eingaben bringen die App nicht zum Absturz. | Q6, Q15 |
| Zuverlässigkeit | 3 Konsistenz | Abweichende Geräte werden erkannt. | Q7 |
| Zuverlässigkeit | 1 Spielgefühl | Eine Runde übersteht den Verlust des Hosts. | Q8 |
| Zuverlässigkeit | 2 Fehlertoleranz | Ein Verbindungsabbruch hat ein faires Ergebnis. | Q9 |
| Kompatibilität | 3 Konsistenz | Verschiedene App-Versionen spielen nie miteinander. | Q10 |
| Wartbarkeit | keines | Regelwerte und Protokoll lassen sich sicher ändern. | Q11, Q12 |
| Übertragbarkeit | keines | Ein Build für iPhone, iPad und Mac. | Q13 |
| Sicherheit und Datenschutz | 5 Betrieb ohne Betreuung | Keine Datenerhebung, kein Backend. | Q14 |
| Sicherheit und Datenschutz | 3 Konsistenz | Befehle einer veränderten App wirken nicht. | Q15 |
| Betrieb | 5 Betrieb ohne Betreuung | Online-Spiele funktionieren über Jahre ohne Entwickler. | Q16 |

## 10.2 Qualitätsszenarien

Jedes Szenario beschreibt einen Auslöser in einer Umgebung und die erwartete Reaktion. Die Art ist Nutzung
(normaler Betrieb), Änderung (des Systems oder seiner Umgebung) oder Fehler. Der Zielwert ist das
Maß, das die Reaktion erfüllen muss. Die Spalte Nachweis zeigt, wie das Szenario geprüft wurde: ein
Messwert mit Quelle, ein Test oder ein Mechanismus im Code. Die Zielwerte für Leistung und Energie (Q1 bis
Q5) sind aus den Messungen in [`docs/energy.md`](../../energy.md) abgeleitet.

| ID | Art | Auslöser und Umgebung | Erwartete Reaktion | Zielwert | Nachweis |
|---|---|---|---|---|---|
| Q1 | Nutzung | Ein Spieler tippt in einem Online-Spiel über Game Center auf „Creep schicken“. | Der Creep erscheint nach der Eingabeverzögerung auf allen Geräten. | höchstens 0,4 s (8 Ticks) | 0,2 bis 0,25 s (4 bis 5 Ticks) in echten Spielen, energy.md Runde 4 |
| Q2 | Nutzung | Ein Online-Spiel von 13 Minuten mit zwei oder drei Personen über Game Center, WLAN, Geräte in verschiedenen Orten. | Das Spiel läuft ohne spürbares Stocken. | weniger als 1 s Wartezeit je Gerät und Spiel | höchstens 0,25 s je Gerät |
| Q3 | Nutzung | Ein Spiel gegen einen Computer, 90 s, auf einem iPhone 17 Pro. | Die App lässt den größten Teil der CPU frei. | höchstens 25 % CPU | 23,8 %, energy.md Runde 1 |
| Q4 | Nutzung | Dasselbe Spiel online gegen ein anderes Gerät über WLAN, 120 s. | Ein Online-Spiel kostet nur wenig mehr Akku als ein Spiel gegen den Computer. | höchstens 10 % mehr Akku für das ganze iPhone | etwa 3 % mehr (Einzelmessung), energy.md Runde 4 |
| Q5 | Nutzung | Der Startbildschirm ist 60 s offen. | Das Menü braucht kaum CPU. | höchstens 3 % CPU | 2,1 %, energy.md Runde 1 |
| Q6 | Fehler | Ein Gerät empfängt eine Nachricht, die sich nicht dekodieren lässt, eine TCP-Nachricht über 1 MB oder ein Setup mit unplausiblen Werten. | Die Nachricht wird ignoriert oder die Verbindung getrennt. | kein Absturz | `RobustnessTests` |
| Q7 | Fehler | Zwei Geräte berechnen verschiedene Zustände (ein Fehler). | Das Spiel hält auf allen Geräten mit einer Meldung an. | erkannt innerhalb von 1 s (20 Ticks) | `NetworkTests` |
| Q8 | Fehler | Der Host verlässt ein Spiel mit drei Personen. | Die beiden anderen spielen nach einem Countdown vom selben Stand aus weiter. | innerhalb von 15 s | `NetworkTests`, `./build.sh quad hostquit` |
| Q9 | Fehler | Der letzte Gegner schaltet in einer Game-Center-Runde das Netz ab. | Das Gerät, das online geblieben ist, gewinnt. | das Gerät ohne Netz gewinnt nie | `ConnectionCheck`, seit Version 1.0.9 |
| Q10 | Änderung | Ein Gerät mit App 1.1 sucht ein Spiel, gleichzeitig sucht ein Gerät mit 1.2. | Die Geräte verbinden sich nicht. In einem Spiel in der Nähe sagt die App dem Spieler, welches Gerät ein Update braucht. | keine Verbindung zwischen verschiedenen Protokollversionen | Bonjour-Dienstname und `playerGroup` |
| Q11 | Änderung | Der Entwickler ändert das Einkommensintervall. | Ein Wert in `Rules.swift` ändert sich. Der Entwickler erhöht Simulations- und Protokollversion und trägt die Änderung in `docs/SPEC.md` ein. | eine Code-Datei geändert | umgesetzt für 15 s, 10 s und 8 s |
| Q12 | Änderung | Der Entwickler ändert das Lockstep-Protokoll. | Automatische Tests prüfen Spiele von zwei bis vier Geräten, auch mit Host-Übergabe. | läuft in Sekunden auf dem Mac, ohne Gerät | 214 Tests des Kernpakets mit Referenzspielen und Nachrichtenformat, `./build.sh quad` |
| Q13 | Nutzung | Die App wird veröffentlicht. | Derselbe Build läuft auf iPhone, iPad und Mac. | kein eigener Code für den Mac | ein Target, „Designed for iPad“ auf dem Mac |
| Q14 | Nutzung | Apple prüft die Datenschutzangaben. | Es werden keine Daten erhoben, es gibt kein Tracking. | Angabe „Keine Daten erfasst“ | Eintrag im App Store |
| Q15 | Fehler | Eine veränderte App sendet einen Befehl, einen Turm ohne genug Credits zu bauen. | Jedes Gerät lehnt den Befehl im selben Tick ab. | Spielzustand auf allen Geräten gleich | Prüfungen in `Game.execute` |
| Q16 | Änderung | Ein Jahr lang arbeitet niemand an der App. | Online-Spiele funktionieren weiter. | kein Server, der ablaufen könnte | hängt nur von Game Center ab (Abschnitt 11) |
