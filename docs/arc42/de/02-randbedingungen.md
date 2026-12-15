# 2 Randbedingungen

## 2.1 Technische Randbedingungen

| Randbedingung | Hintergrund |
|---|---|
| iOS und iPadOS ab 17; Mac als „Designed for iPad“-App | Der Mac führt die iPad-App unverändert auf Apple Silicon aus. Es gibt kein eigenes macOS-Target. |
| Swift und SwiftUI, Xcode ab 16 | Nativer Code für den geringsten Energiebedarf und vollen Zugriff auf GameKit und das Network-Framework. |
| Game Center für das Online-Spiel | Game Center gibt es nur auf Apple-Geräten. Es läuft nicht im Simulator, daher braucht jeder Online-Test zwei echte Geräte mit zwei Apple-Konten. |
| Party-Codes erst ab iOS 26 | Game-Center-Aktivitäten mit Party-Code (`GKGameActivity`) gibt es erst ab iOS 26. Ältere Geräte können einladen und zufällige Gegner finden. |
| Erlaubnis für das lokale Netzwerk | Spiele in der Nähe nutzen Bonjour. Der Spieler wird einmal um die Erlaubnis für das lokale Netzwerk gebeten. |
| Tick von 50 ms | Das Original rechnet 20 Ticks pro Sekunde. Die Neuauflage behält das bei, weil alle Geschwindigkeiten und Nachladezeiten in den Regeln in Ticks angegeben sind. |

## 2.2 Organisatorische Randbedingungen

| Randbedingung | Hintergrund |
|---|---|
| Ein Entwickler, der mit einem KI-Assistenten arbeitet | Der gesamte Code ist mit Claude entstanden. Jede Regel muss im Code, in den Tests oder in `docs/` stehen. |
| Kein eigener Server | Die Server des Originals von 2008 mussten gepatcht und neu gestartet werden. Die Studierenden, die sie gebaut hatten, waren nach dem Semester weg. Die Neuauflage muss ohne einen Dienst auskommen, den jemand pflegen muss. |
| Kostenlose App ohne Werbung und Tracking | Der App Store führt CreepSmash als App ohne Datenerhebung. |
| Wenige App-Store-Veröffentlichungen | Jede Veröffentlichung geht durch Apples Prüfung. Änderungen werden gebündelt. Testversionen gehen an TestFlight. |
| Tests auf dem Mac des Entwicklers | `./build.sh` führt die Kern-Tests aus und baut die App. `./build.sh duo` und `./build.sh quad` lassen zwei bis vier Simulatoren über das lokale Netz gegeneinander spielen. |

## 2.3 Konventionen und rechtliche Randbedingungen

| Randbedingung | Hintergrund |
|---|---|
| MIT-Lizenz für die Neuauflage | Das Original steht unter der GPLv3, die als unvereinbar mit dem App Store gilt. Die Autoren des Originals waren nicht erreichbar. Deshalb sind alle Grafiken, Töne, Musikstücke und Karten neu. Die Tests verwenden nur die Wegpunkte der Original-Karte „Blue“, um die Regeln zu prüfen. |
| Schriften unter der SIL Open Font License | Press Start 2P, VT323 und Orbitron; die Lizenztexte liegen neben den Schriften. |
| Englisch im Repository | Code, Kommentare, Commit-Nachrichten und Dokumentation sind englisch. Diese Architekturdokumentation gibt es zusätzlich auf Deutsch. Die App selbst ist englisch und deutsch. |
| Versionsschema 1.M.P (Build B) | M ändert sich bei jeder Änderung, die das Netzwerkspiel mit älteren Versionen bricht, P zählt die Commits innerhalb von M (siehe Abschnitt 8.6). |
