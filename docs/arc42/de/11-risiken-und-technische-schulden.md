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
| R8 | Eine Person betreut die App allein. | sicher / mittel | Regeln in `docs/SPEC.md`, Entscheidungen in dieser Dokumentation, Assets aus Skripten, 187 Kern-Tests. |

## 11.2 Technische Schulden

| Nr. | Schuld | Auswirkung | Möglicher Schritt |
|---|---|---|---|
| D1 | `Network.swift` hat rund 1.400 Zeilen: Nachrichten, Warteraum, Lockstep, Pause und Übergabe in einer Datei. | Änderungen am Protokoll sind schwer zu prüfen. | Aufteilen in Dateien je Baustein (Nachrichten, Warteraum, `NetworkMatch`, Übergabe). |
| D2 | `GameController.swift` (rund 780 Zeilen) und `GameScreen.swift` (rund 840 Zeilen) mischen mehrere Aufgaben. | Änderungen an Oberfläche und Spielsteuerung treffen dieselben Dateien. | Aufbereitung des HUD und Netzwerkdiagnose in eigene Typen verschieben. |
| D3 | Online-Spiele behalten die Computergegner der Simulationsversion 7. Spiele auf einem Gerät nutzen Version 10. | Zwei Varianten der Bot-Logik existieren nebeneinander. | Die alte Variante mit der nächsten Protokollversion entfernen. |
| D4 | Es gibt keine UI-Tests. | Layoutfehler auf iPhone, iPad und Mac fallen nur von Hand und auf Bildschirmfotos von `./build.sh shot` auf. | Snapshot-Tests für die wichtigsten Bildschirme. |
| D5 | Game Center lässt sich im Simulator nicht testen. | Jede Änderung am Online-Spiel braucht einen Test mit zwei Personen auf echten Geräten. | Den Game-Center-Code dünn halten. Alles hinter `Transport` mit Verbindungen im Speicher testen. |
| D6 | Das Kernpaket nutzt `unsafeFlags(["-O"])` für Debug-Builds. | Andere Pakete können es nicht als Abhängigkeit einbinden. Das Debuggen des Kerns ist schwerer. | Vertretbar, solange nur diese App den Kern nutzt. |
| D7 | Eigene Karten (`customMaps`) und iCloud-Abgleich (`customMapCloudSync`) liegen hinter Funktionsschaltern. Netzwerkspiele auf eigenen Karten sind noch nicht gebaut. | Code, den Nutzer der App-Store-Version nicht erreichen. | Nach der TestFlight-Phase freigeben oder entfernen. iCloud-Capability einrichten. |
| D8 | Im README steht Game Center noch unter „Open“. | Veraltete Dokumentation. | README aktualisieren. |
