# 11 Risiken und technische Schulden

## 11.1 Risiken

| Nr. | Risiko | Wahrscheinlichkeit / Auswirkung | Maßnahme |
|---|---|---|---|
| R1 | Apple ändert oder entfernt Game-Center-Funktionen, die das Online-Spiel braucht (`GKMatch`, `GKGameActivity`). | gering / hoch | Wegen der Schnittstelle `Transport` hängt der Kern nicht von Game Center ab. Ein anderer Transport ließe sich ergänzen, ohne Warteraum, Spiel oder Übergabe zu ändern. |
| R2 | Bei drei oder vier Personen zerfällt das Netz während des Spiels in zwei Gruppen. Jede Gruppe spielt ihr eigenes Spiel weiter. | gering / mittel | Bekannte Grenze. Die Ergebnisse der beiden Gruppen unterscheiden sich. Es gibt keinen Schiedsrichter, der das regeln könnte (ADR-1). |
| R3 | Wer die Verbindung verliert, kann nicht wieder einsteigen. | mittel / mittel | Wiedereinstieg ist geplant, aber wegen des Aufwands verschoben. Ein Gerät, das wieder einsteigt, bräuchte die fehlenden Pakete wie bei einer Übergabe. |
| R4 | Zufällige Gegner finden sich selten, weil Game Center nur Spieler zusammenbringt, die im selben Moment suchen. | hoch / mittel | Einladungen und Party-Codes funktionieren ohne Glück. Freie Plätze können Computer übernehmen. |
| R5 | Mit vier Personen sendet der Host etwa 180 Nachrichten pro Sekunde (gerechnet, nicht gemessen). | mittel / gering | Mit vier echten Geräten messen. Falls nötig, könnte der Host die weitergeleiteten Nachrichten bündeln. |
| R6 | Spieler mit Android können nicht mit Spielern mit iPhone spielen. Eine Android-Version bräuchte einen anderen Dienst für die Spielersuche oder einen Server. | sicher / mittel | Bisher keine Android-Version. Ein gemeinsames Protokoll (`NetMessage` als JSON) würde plattformübergreifendes Spielen später möglich machen. |
| R7 | Eine Änderung an Compiler oder Bibliothek bricht den Determinismus zwischen App-Versionen mit derselben Protokollversion. | gering / hoch | Nur ganze Zahlen (ADR-3), Prüfsumme alle 20 Ticks, Release-Builds einer Version für alle Plattformen. |
| R8 | Eine Person betreut die App allein. | sicher / mittel | Regeln in `docs/SPEC.md`, Entscheidungen in dieser Dokumentation, Assets aus Skripten, 213 Tests des Kernpakets und App-Tests. |

## 11.2 Technische Schulden

| Nr. | Schuld | Auswirkung | Möglicher Schritt |
|---|---|---|---|
| D3 | Online-Spiele behalten die Computergegner der Simulationsversion 7. Spiele auf einem Gerät nutzen Version 10. | Zwei Varianten der Bot-Logik existieren nebeneinander. | Die alte Variante mit Protokollversion 9 (Version 1.2) entfernen. |
| D5 | Game Center lässt sich im Simulator nicht testen. | Spielersuche und Nachrichten über Game Center brauchen einen Test mit zwei Personen auf echten Geräten. | `GameCenter` ist in kleine Dateien aufgeteilt. Seine reinen Regeln prüft `GameCenterRulesTests`. Alles hinter `Transport` wird mit Verbindungen im Speicher getestet. |
| D7 | Eigene Karten (`customMaps`) und iCloud-Abgleich (`customMapCloudSync`) liegen hinter Funktionsschaltern. Netzwerkspiele auf eigenen Karten gibt es noch nicht. | Codepfade, die Nutzer der App-Store-Version nicht erreichen. | Mit Version 1.2 freigeben. Die iCloud-Capability einrichten. |

## 11.3 Abgebaute technische Schulden

| Nr. | Schuld | Lösung |
|---|---|---|
| D1 | `Network.swift` hatte rund 1.400 Zeilen: Nachrichten, Warteraum, Lockstep, Pause und Übergabe in einer Datei. | Aufgeteilt in `NetMessages`, `Lobby`, `NetworkMatch` mit Erweiterungen für Pause, Spieler, Revanche und Übergabe sowie `RoundTripMeter`. |
| D2 | `GameController.swift` (rund 780 Zeilen) und `GameScreen.swift` (rund 840 Zeilen) mischten mehrere Aufgaben. | `GameController` hat jetzt rund 450 Zeilen und nutzt `GameHUD`, `OnlineRound`, `ConnectionMonitor` und `Scorekeeper`. `GameScreen` hat 85 Zeilen. Layouts und Overlays haben eigene Dateien. |
| D4 | Es gab keine UI-Tests. | Bildschirm-Snapshots auf drei Gerätegrößen und XCUITest-Abläufe (`./build.sh uitest`). |
| D6 | Das Kernpaket nutzte `unsafeFlags(["-O"])` für Debug-Builds. | `build.sh` gibt die Optimierung von außen vor. Andere Pakete können den Kern wieder als Abhängigkeit nutzen. |
| D8 | In der README stand Game Center noch unter „Open“. | README aktualisiert. Für bekannte Grenzen verweist sie auf Abschnitt 11. |
| D9 | Views und Modelle griffen über `.shared` auf Game Center, Rekorde und Ton zu. | Eine Composition Root, Dienste als Protokolle (ADR-11, Abschnitt 8.13). |
| D10 | Die Regeln für Pause und Übergabe waren in `NetworkMatch` mit der Verarbeitung der Nachrichten vermischt. | Zustandsautomaten mit reinen Übergängen und eigenen Tests (Abschnitt 8.4). |
| D11 | `MultiplayerView`, `MapEditorView`, `GameReportView` und `MenuView` hatten 400 bis 600 Zeilen. | Aufgeteilt in kleinere Views, zum Beispiel `MatchmakingStatus`, `MapEditorSidePanel`, `GameReportCharts`, `SetupView`. |
