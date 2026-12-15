# 12 Glossar

Begriffe aus dem Code bleiben englisch. Die englische Bezeichnung steht in Klammern, wo sie im Code
vorkommt.

## Begriffe aus dem Spiel

| Begriff | Bedeutung |
|---|---|
| Abwehranteil (defense share) | Credits, die ein Spieler in Türme gesteckt hat, als Anteil aller Credits, die der Spieler verdient hat. |
| Abwehrquote (defense rate) | Anteil der ankommenden Creep-Gesundheit, den die Türme eines Spielers vernichtet haben. Teil der Auswertung nach dem Spiel. |
| Auslastung (utilization) | Ankommende Creep-Gesundheit im Verhältnis zu dem Schaden, den die gebauten Türme anrichten könnten. Eine niedrige Auslastung bedeutet Überprovisionierung. |
| Computergegner (Bot) | Ein Spieler, den die App berechnet, in den Stärken leicht, normal und schwer. Heißt in Netzwerkspielen CPU1, CPU2 … |
| Creep | Eine Einheit, die den Weg entlangläuft. 16 Typen, von Mercury (50 Credits) bis Fat Colossus (1.000.000 Credits). |
| Credits | Das Geld eines Spielers. Start: 500. |
| Einkommen (income) | Credits, die jeder Spieler alle 8 Sekunden bekommt. Jeder geschickte Creep erhöht das Einkommen des Absenders dauerhaft. |
| Karte (map) | Wegpunkte und gesperrte Felder. 14 eingebaute Karten, dazu eigene Karten in TestFlight-Versionen. |
| Kopfgeld (bounty) | Credits, die ein Spieler bekommt, wenn ein Turm auf seinem Spielfeld einen Creep zerstört. |
| Leben (lives) | Jeder Spieler beginnt mit 20. Ein Creep, der das Ende des Wegs erreicht, kostet ein Leben. |
| Ring | Die Reihenfolge der Spieler: 1 → 2 → 3 → 4 → 1. Creeps gehen zum nächsten lebenden Spieler im Ring. |
| Schnellbahn (fast lane) | Ein gerader Wegabschnitt, auf dem Creeps zwei- bis viermal so schnell laufen. |
| Sendemodus (send mode) | Wer einen Creep bekommt: der nächste Spieler, alle Gegner oder ein zufälliger Gegner. Jeder Spieler kann ihn während des Spiels umschalten. |
| Spielfeld (board) | Der Bereich eines Spielers: 16 × 16 Felder zu 20 Pixeln mit dem Weg der Karte. Jeder Spieler hat ein Spielfeld mit derselben Karte. |
| Sprung (jump) | Zwei weit auseinanderliegende Wegpunkte. Creeps fliegen in der Zeit eines Felds hinüber. Als zwei Portale gezeichnet. |
| Turm (tower) | Ein Bauwerk auf einem Feld des eigenen Spielfelds, das auf Creeps schießt. 6 Typen (Basic, Slow, Splash, Rocket, Speed, Ultimate) mit bis zu 4 Stufen. |
| Welle (wave) | Mehrere Creeps eines Typs, nacheinander geschickt. Ein Spieler schickt Creeps, solange er den Knopf hält. Computer schicken Wellen von bis zu 20. |
| Zielstrategie (target strategy) | Wie ein Turm sein Ziel wählt: nächster, entferntester, schnellster, stärkster, schwächster, wahlweise festgehalten. |

## Technische Begriffe

| Begriff | Bedeutung |
|---|---|
| Befehl (command) | Eine Aktion eines Spielers: bauen, aufrüsten, verkaufen, Strategie ändern, Creep schicken, Sendemodus ändern, aufgeben. |
| Bonjour | Apples Protokoll, um Dienste im lokalen Netz zu finden. Genutzt für Spiele in der Nähe. |
| Bündel (`NetBundle`) | Die Nachricht, die ein Gerät in jedem Tick sendet: seine Befehle bis Tick T, wahlweise Prüfsummen, Ping und Pongs. |
| Determinismus | Dieselben Startwerte und dieselben Befehle ergeben auf jedem Gerät dasselbe Spiel. |
| Eingabeverzögerung (input delay) | Anzahl der Ticks zwischen einem Tipp und dem Tick, in dem der Befehl wirkt. 4 bis 8 Ticks. |
| Game Center | Apples Spieledienst: Anmeldung, Spielersuche, Nachrichten, Bestenlisten und Erfolge. |
| Gast (guest) | Ein Gerät in einer Runde, das nicht Host ist. Es ist nur mit dem Host verbunden. |
| `GKMatch` | Das GameKit-Objekt, das die Geräte einer Online-Runde verbindet. |
| Host | Das Gerät, das eine Runde eröffnet (Gastgeber). Es leitet die Bündel der Gäste weiter und regelt Pause und Aufgabe. Zu Beginn Spieler 0. |
| Host-Übergabe (handover) | Übergabe der Host-Rolle an ein anderes Gerät, wenn der Host weg ist (ADR-7). |
| Lockstep | Netzwerkverfahren, bei dem alle Geräte dasselbe Spiel berechnen und nur Befehle austauschen (ADR-2). |
| `Match` | Das Protokoll im Kern für ein laufendes Spiel. `LocalMatch` gegen den Computer, `NetworkMatch` über das Netz. |
| `MeshLink` | Macht aus einem Game-Center-Match Punkt-zu-Punkt-Verbindungen (`Transport`). |
| NetLog | Netzwerkprotokoll der Testversionen in `Documents/netlog.txt`. |
| Party-Code | Ein Code der Game-Center-Aktivitäten (iOS 26), mit dem Freunde einer Runde beitreten. |
| Postels Gesetz | „Be conservative in what you send, be liberal in what you accept.“ In CreepSmash: jeden Wert von außen prüfen und nie daran abstürzen (Abschnitt 8.2). |
| Protokollversion | `NetMessage.protocolVersion`. Steigt bei jeder inkompatiblen Änderung. Nur Geräte mit derselben Version spielen zusammen. |
| Prüfsumme (checksum) | Ein FNV-1a-Hash (64 Bit) über den Spielzustand. Wird alle 20 Ticks verglichen. |
| Rundlauf (round trip) | Zeit für einen Ping an ein anderes Gerät und seine Antwort. Grundlage der Eingabeverzögerung. |
| Simulationsversion | `NetMessage.simulationVersion`. Steigt bei jeder Änderung an Regeln oder Simulation. Gespeicherte Spiele einer anderen Version werden verworfen. |
| Tick | Ein Schritt der Simulation, 50 ms. 20 Ticks pro Sekunde. |
| `Transport` | Die Schnittstelle für eine Verbindung zu einem anderen Gerät: vollständig, in Reihenfolge, ohne Verlust. |
| Warteraum (lobby) | Der Raum vor einem Netzwerkspiel: Plätze für Menschen und Computer. |
