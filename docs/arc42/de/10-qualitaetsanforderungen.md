# 10 Qualitätsanforderungen

## 10.1 Übersicht der Qualitätsanforderungen

Verfeinert die Qualitätsziele aus Abschnitt 1.2. Merkmale nach ISO/IEC 25010, Szenarien in 10.2.

| Merkmal | Qualitätsziel (Abschnitt 1.2) | Anforderung | Szenarien |
|---|---|---|---|
| Effizienz | 1 Spielgefühl | Tipps wirken schnell, Online-Spiele hängen nicht. | Q1, Q2 |
| Effizienz | 4 Energieeffizienz | Wenig CPU und Akku in Menüs, im Spiel und online. | Q3, Q4, Q5, Q17 |
| Zuverlässigkeit | 2 Fehlertoleranz | Fehlerhafte oder feindliche Eingaben bringen die App nicht zum Absturz. | Q6, Q15 |
| Zuverlässigkeit | 3 Konsistenz | Abweichende Geräte werden erkannt. | Q7 |
| Zuverlässigkeit | 1 Spielgefühl | Eine Runde übersteht den Verlust des Hosts. | Q8 |
| Zuverlässigkeit | 2 Fehlertoleranz | Ein Verbindungsabbruch hat ein faires Ergebnis. | Q9 |
| Kompatibilität | 3 Konsistenz | Verschiedene App-Versionen spielen nie miteinander. | Q10 |
| Wartbarkeit | keines | Regelwerte und Protokoll lassen sich sicher ändern. | Q11, Q12 |
| Übertragbarkeit | keines | Ein Build für iPhone, iPad und Mac. | Q13 |
| Sicherheit und Datenschutz | 5 Betrieb ohne Betreuung | Keine personenbezogenen Daten, kein eigenes Backend. | Q14 |
| Sicherheit und Datenschutz | 3 Konsistenz | Befehle einer veränderten App wirken nicht. | Q15 |
| Betrieb | 5 Betrieb ohne Betreuung | Online-Spiele funktionieren über Jahre ohne Entwickler. | Q16 |

## 10.2 Qualitätsszenarien

Art: Nutzung (normaler Betrieb), Änderung (des Systems oder der Umgebung), Fehler. Zielwert: das Maß, das
die Reaktion erfüllen muss. Nachweis: Messwert mit Quelle, Test oder Mechanismus im Code. Zielwerte Q1 bis
Q5 abgeleitet aus [`docs/energy.md`](../../energy.md).

| ID | Art | Auslöser und Umgebung | Erwartete Reaktion | Zielwert | Nachweis |
|---|---|---|---|---|---|
| Q1 | Nutzung | Tipp auf „Creep schicken“ im Online-Spiel über Game Center | Creep erscheint nach der Eingabeverzögerung auf allen Geräten | ≤ 0,4 s (8 Ticks) | 0,2 bis 0,25 s (4 bis 5 Ticks) in echten Spielen, energy.md Runde 4 |
| Q2 | Nutzung | Online-Spiel von 13 Minuten, zwei oder drei Personen, Game Center, WLAN, verschiedene Orte | Kein spürbares Stocken | < 1 s Warten je Gerät und Spiel | ≤ 0,25 s je Gerät |
| Q3 | Nutzung | Spiel gegen einen Computer, 90 s, iPhone 17 Pro | Der größte Teil der CPU bleibt frei | ≤ 25 % CPU | 23,8 %, energy.md Runde 1 |
| Q4 | Nutzung | Dasselbe Spiel online gegen ein anderes Gerät, WLAN, 120 s | Nur wenig mehr Akku als gegen den Computer | ≤ 10 % mehr Akku, ganzes iPhone | etwa 3 % (Einzelmessung), energy.md Runde 4 |
| Q5 | Nutzung | Startbildschirm 60 s offen | Kaum CPU | ≤ 3 % CPU | 2,1 %, energy.md Runde 1 |
| Q6 | Fehler | Nicht dekodierbare Nachricht, TCP-Nachricht > 1 MB, unplausibles Setup | Nachricht ignoriert oder Verbindung getrennt | kein Absturz | `RobustnessTests` |
| Q7 | Fehler | Zwei Geräte berechnen verschiedene Zustände (Fehler) | Spiel hält auf allen Geräten mit Meldung an | erkannt innerhalb 1 s (20 Ticks) | `NetworkTests` |
| Q8 | Fehler | Host verlässt ein Spiel zu dritt | Die beiden anderen spielen nach einem Countdown vom selben Stand weiter | innerhalb 15 s | `NetworkTests`, `MatchStateTests`, `./build.sh quad hostquit` |
| Q9 | Fehler | Letzter Gegner schaltet in einer Game-Center-Runde das Netz ab | Das Gerät, das online blieb, gewinnt | Gerät ohne Netz gewinnt nie | `ConnectionCheck`, seit 1.0.9 |
| Q10 | Änderung | App 1.1 und App 1.2 suchen gleichzeitig | Keine Verbindung. In der Nähe sagt die App, welche Seite neuer ist. | keine Verbindung über Protokollversionen hinweg | Bonjour-Dienstname, `playerGroup` |
| Q11 | Änderung | Entwickler ändert das Einkommensintervall | Ein Wert in `Rules.swift`. Simulations- und Protokollversion erhöht, `docs/SPEC.md` nachgeführt. | eine Codedatei geändert | erledigt für 15 s, 10 s, 8 s |
| Q12 | Änderung | Entwickler ändert das Lockstep-Protokoll | Automatische Tests spielen zwei bis vier Geräte, auch mit Übergabe | Sekunden auf dem Mac, ohne Gerät | 226 Tests des Kernpakets mit Referenzspielen und Nachrichtenformat, `./build.sh quad` |
| Q13 | Nutzung | Veröffentlichung | Derselbe Build auf iPhone, iPad und Mac | kein eigener Code für den Mac | ein Target, „Designed for iPad“ auf dem Mac |
| Q14 | Nutzung | Apple prüft die Datenschutzangaben | Nur der anonyme Eintrag der Online-Anzeige (8.11), kein Tracking | „Nicht mit dir verknüpfte Daten“: Produktinteraktion | Eintrag im App Store |
| Q15 | Fehler | Veränderte App sendet „Turm bauen“ ohne genug Credits | Jedes Gerät lehnt im selben Tick ab | gleicher Zustand auf allen Geräten | Prüfungen in `Game.execute` |
| Q16 | Änderung | Ein Jahr arbeitet niemand an der App | Online-Spiele funktionieren weiter | kein Server, der ablaufen könnte | hängt nur von Game Center ab, CloudKit nur für die Online-Anzeige (Abschnitt 11) |
| Q17 | Nutzung | Ergebnisbildschirm nach einem Spiel gegen einen Computer 30 s offen, Simulator auf dem Mac | Spielfelder werden nicht mehr gezeichnet | ≤ 5 % der Arbeit im Spiel | 2 % (0,21 Mrd. Instruktionen, ein Spiel 11,21), energy.md Runde 5 |
