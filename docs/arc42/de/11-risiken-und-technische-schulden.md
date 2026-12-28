# 11 Risiken und technische Schulden

## 11.1 Risiken

| Nr. | Risiko | Wahrscheinlichkeit / Auswirkung | Maßnahme |
|---|---|---|---|
| R1 | Apple ändert oder entfernt Game-Center-Funktionen, die das Online-Spiel braucht (`GKMatch`, `GKGameActivity`). | gering / hoch | Der Kern kennt nur `Transport`. Ein anderer Transport braucht keine Änderung an Warteraum, Spiel oder Übergabe. |
| R2 | Bei drei oder vier Personen zerfällt das Netz während des Spiels in zwei Gruppen. Jede Gruppe spielt ihr eigenes Spiel weiter. | gering / mittel | Bekannte Grenze. Die Ergebnisse der beiden Gruppen unterscheiden sich. Es gibt keinen Schiedsrichter, der das regeln könnte (ADR-1). |
| R3 | Wer die Verbindung verliert, kann nicht wieder einsteigen. | mittel / mittel | Wiedereinstieg ist geplant, aber wegen des Aufwands verschoben. Ein Gerät, das wieder einsteigt, bräuchte die fehlenden Pakete wie bei einer Übergabe. |
| R4 | Zufällige Gegner sind selten: Game Center bringt nur Spieler zusammen, die im selben Moment suchen. | hoch / mittel | Einladungen und Party-Codes brauchen kein Glück. Die Online-Anzeige zeigt vorher, ob jemand sucht (ADR-12). Nach 30 s besetzen Computer die freien Plätze neben gefundenen Mitspielern. Ohne Fund sucht der Spieler weiter oder spielt gegen Computer. |
| R5 | Mit vier Personen sendet der Host etwa 180 Nachrichten pro Sekunde (gerechnet, nicht gemessen). | mittel / gering | Mit vier echten Geräten messen. Falls nötig, bündelt der Host weitergeleitete Nachrichten. |
| R6 | Spieler mit Android können nicht mit Spielern mit iPhone spielen. Eine Android-Version bräuchte einen anderen Dienst für die Spielersuche oder einen Server. | sicher / mittel | Bisher keine Android-Version. Ein gemeinsames Protokoll (`NetMessage` als JSON) würde plattformübergreifendes Spielen später möglich machen. |
| R7 | Eine Änderung an Compiler oder Bibliothek bricht den Determinismus zwischen App-Versionen mit derselben Protokollversion. | gering / hoch | Nur ganze Zahlen (ADR-3), Prüfsumme alle 20 Ticks, Release-Builds einer Version für alle Plattformen. |
| R8 | Eine Person betreut die App allein. | sicher / mittel | Regeln in `docs/SPEC.md`, Entscheidungen in dieser Dokumentation, Assets aus Skripten, 226 Pakettests und App-Tests. |
| R9 | Ein Spieler nutzt eine veränderte App. Er kann eine Runde ohne Sieger abbrechen (falsche Prüfsumme), einen Computergegner für sich spielen lassen, als Host andere Spieler hinauswerfen und falsche Bestzeiten an Game Center melden. | gering / mittel | Bekannte Grenze: Es gibt keinen Schiedsrichter (ADR-1). Mehr Leben, Credits oder Einkommen bringen ihm nichts, weil jedes Gerät selbst rechnet (ADR-2). Als Gast kann er andere nicht aufgeben lassen (Abschnitt 8.3). |

## 11.2 Technische Schulden

| Nr. | Schuld | Auswirkung | Möglicher Schritt |
|---|---|---|---|
| D5 | Game Center lässt sich im Simulator nicht testen. | Spielersuche und Nachrichten über Game Center brauchen einen Test mit zwei Personen auf echten Geräten. | `GameCenter` in kleine Dateien aufgeteilt, reine Regeln in `GameCenterRulesTests`. Alles hinter `Transport` im Speicher getestet. |
| D7 | Der iCloud-Abgleich eigener Karten (`customMapCloudSync`) liegt hinter einem Funktionsschalter. | Eigene Karten bleiben auf dem Gerät, auf dem sie entstanden sind. | Die iCloud-Capability einrichten und den Abgleich mit Version 1.2.1 einschalten. |

## 11.3 Abgebaute technische Schulden

| Nr. | Schuld | Lösung |
|---|---|---|
| D1 | `Network.swift` hatte rund 1.400 Zeilen: Nachrichten, Warteraum, Lockstep, Pause und Übergabe in einer Datei. | Aufgeteilt in `NetMessages`, `Lobby`, `NetworkMatch` mit Erweiterungen für Pause, Spieler, Revanche und Übergabe sowie `RoundTripMeter`. |
| D2 | `GameController.swift` (rund 780 Zeilen) und `GameScreen.swift` (rund 840 Zeilen) mischten mehrere Aufgaben. | `GameController` hat jetzt rund 450 Zeilen und nutzt `GameHUD`, `OnlineRound`, `ConnectionMonitor` und `Scorekeeper`. `GameScreen` hat 85 Zeilen. Layouts und Overlays haben eigene Dateien. |
| D3 | Online-Spiele behielten die Computergegner der Simulationsversion 7, Spiele auf einem Gerät nutzten Version 10. | Mit Protokollversion 9 (Version 1.2) spielen alle Spiele mit denselben Computergegnern. |
| D4 | Es gab keine UI-Tests. | Bildschirm-Snapshots auf drei Gerätegrößen und XCUITest-Abläufe (`./build.sh uitest`). |
| D6 | Das Kernpaket nutzte `unsafeFlags(["-O"])` für Debug-Builds. | `build.sh` gibt die Optimierung von außen vor. Andere Pakete können den Kern wieder als Abhängigkeit nutzen. |
| D8 | In der README stand Game Center noch unter „Open“. | README aktualisiert. Für bekannte Grenzen verweist sie auf Abschnitt 11. |
| D9 | Views und Modelle griffen über `.shared` auf Game Center, Rekorde und Ton zu. | Eine Composition Root, Dienste als Protokolle (ADR-11, Abschnitt 8.13). |
| D10 | Die Regeln für Pause und Übergabe waren in `NetworkMatch` mit der Verarbeitung der Nachrichten vermischt. | Zustandsautomaten mit reinen Übergängen und eigenen Tests (Abschnitt 8.4). |
| D11 | `MultiplayerView`, `MapEditorView`, `GameReportView` und `MenuView` hatten 400 bis 600 Zeilen. | Aufgeteilt in kleinere Views, zum Beispiel `MatchmakingStatus`, `MapEditorSidePanel`, `GameReportCharts`, `SetupView`. |
| D12 | Eigene Karten nur in Debug- und TestFlight-Versionen, keine Netzwerkspiele auf eigenen Karten. | Seit Version 1.2 in jeder Version. Die Karte reist als Text mit der Runde und wird bei jedem Gast wie eine importierte Datei geprüft (`MatchMap`). |
