# 12 Glossar

Begriffe mit bestimmter Bedeutung in dieser Dokumentation, mit dem Begriff der englischen Fassung und des
Codes.

| Begriff | Englisch | Bedeutung |
|---|---|---|
| Abwehranteil | defense share | Credits, die ein Spieler in Türme gesteckt hat, als Anteil aller Credits, die der Spieler verdient hat. |
| Abwehrquote | defense rate | Anteil der ankommenden Creep-Gesundheit, den die Türme eines Spielers vernichtet haben. Teil der Auswertung nach dem Spiel. |
| Auslastung | utilization | Ankommende Creep-Gesundheit im Verhältnis zu dem Schaden, den die gebauten Türme anrichten könnten. Eine niedrige Auslastung bedeutet Überprovisionierung. |
| Befehl | command | Eine Aktion eines Spielers: bauen, aufrüsten, verkaufen, Strategie ändern, Creep schicken, Sendemodus ändern, aufgeben. |
| Bündel | bundle | Die Nachricht, die ein Gerät in jedem Tick sendet: seine Befehle bis Tick T, wahlweise Prüfsummen, Ping und Pongs. |
| Computergegner | computer opponent (bot) | Ein Spieler, den die App berechnet, in den Stärken leicht, normal und schwer. Heißt in Netzwerkspielen CPU1, CPU2 … |
| Creep | creep | Eine Einheit, die den Weg entlangläuft. 16 Typen, von Mercury (50 Credits) bis Fat Colossus (1.000.000 Credits). |
| Determinismus | determinism | Dieselben Startwerte und dieselben Befehle ergeben auf jedem Gerät dasselbe Spiel. |
| Eingabeverzögerung | input delay | Anzahl der Ticks zwischen einem Tipp und dem Tick, in dem der Befehl wirkt. 4 bis 8 Ticks. |
| Einkommen | income | Credits, die jeder Spieler alle 8 Sekunden bekommt. Jeder geschickte Creep erhöht das Einkommen des Absenders dauerhaft. |
| Gast | guest | Ein Gerät in einer Runde, das nicht Host ist. Es ist nur mit dem Host verbunden. |
| Host | host | Das Gerät, das eine Runde eröffnet (Gastgeber). Es leitet die Bündel der Gäste weiter und regelt Pause und Aufgabe. Zu Beginn Spieler 0. |
| Host-Übergabe | handover | Übergabe der Host-Rolle an ein anderes Gerät, wenn der Host weg ist (ADR-7). |
| Karte | map | Wegpunkte und gesperrte Felder. 14 eingebaute Karten und eigene Karten. |
| Lockstep | lockstep | Netzwerkverfahren, bei dem alle Geräte dasselbe Spiel berechnen und nur Befehle austauschen (ADR-2). |
| `Match` | `Match` | Das Protokoll im Kern für ein laufendes Spiel. `LocalMatch` gegen den Computer, `NetworkMatch` über das Netz. |
| Online-Anzeige | online count | Zeile auf der Mehrspielerseite: wie viele andere Apps derselben Version offen sind, wie viele davon suchen. Aus CloudKit (ADR-12). |
| Party-Code | party code | Ein Code der Game-Center-Aktivitäten (iOS 26), mit dem Freunde einer Runde beitreten. Die App erzeugt ihn mit 3+3 Zeichen, etwa 7HQ-X2M. Angezeigt und getippt wird er ohne Bindestrich (7HQX2M), die App setzt ihn für Game Center ein. |
| Postels Gesetz | Postel's law | „Be conservative in what you send, be liberal in what you accept.“ In CreepSmash: jeden Wert von außen prüfen und nie daran abstürzen (Abschnitt 8.3). |
| Protokollversion | protocol version | `NetMessage.protocolVersion`. Steigt bei jeder inkompatiblen Änderung. Nur Geräte mit derselben Version spielen zusammen. |
| Prüfsumme | checksum | Ein FNV-1a-Hash (64 Bit) über den Spielzustand. Wird alle 20 Ticks verglichen. |
| Ring | ring | Die Reihenfolge der Spieler: 1 → 2 → 3 → 4 → 1. Creeps gehen zum nächsten lebenden Spieler im Ring. |
| Rundlauf | round trip | Zeit für einen Ping an ein anderes Gerät und seine Antwort. Grundlage der Eingabeverzögerung. |
| Sendemodus | send mode | Wer einen Creep bekommt: der nächste Spieler, alle Gegner oder ein zufälliger Gegner. Jeder Spieler kann ihn während des Spiels umschalten. |
| Simulationsversion | simulation version | `NetMessage.simulationVersion`. Steigt bei jeder Änderung an Regeln oder Simulation. Gespeicherte Spiele einer anderen Version werden verworfen. |
| Spielfeld | board | Der Bereich eines Spielers: 16 × 16 Felder zu 20 Pixeln mit dem Weg der Karte. Jeder Spieler hat ein Spielfeld mit derselben Karte. |
| Tick | tick | Ein Schritt der Simulation, 50 ms. 20 Ticks pro Sekunde. |
| `Transport` | `Transport` | Die Schnittstelle für eine Verbindung zu einem anderen Gerät: vollständig, in Reihenfolge, ohne Verlust. |
| Turm | tower | Ein Bauwerk auf einem Feld des eigenen Spielfelds, das auf Creeps schießt. 6 Typen (Basic, Slow, Splash, Rocket, Speed, Ultimate) mit bis zu 4 Stufen. |
| Unentschieden | draw | Die letzten Spieler scheiden im selben Tick aus. Niemand gewinnt. |
| Warteraum | lobby | Der Raum vor einem Netzwerkspiel: Plätze für Menschen und Computer. |
| Zielstrategie | target strategy | Wie ein Turm sein Ziel wählt: nächster, entferntester, schnellster, stärkster, schwächster, wahlweise festgehalten. |
