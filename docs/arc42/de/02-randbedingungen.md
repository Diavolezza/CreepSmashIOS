# 2 Randbedingungen

## 2.1 Technische Randbedingungen

| Randbedingung | Hintergrund | Konsequenz |
|---|---|---|
| iOS und iPadOS ab 17; Mac als „Designed for iPad“-App | Der Mac führt die iPad-App unverändert auf Apple Silicon aus. Es gibt kein eigenes macOS-Target. | Kein Code speziell für macOS. Die Oberfläche muss auch mit Maus und Tastatur funktionieren. Funktionen, die neuer als iOS 17 sind, brauchen eine Verfügbarkeitsprüfung. |
| Swift und SwiftUI, Xcode ab 16 | Nativer Code für den geringsten Energiebedarf und vollen Zugriff auf GameKit und das Network-Framework. | Keine Spiel-Engine: Die Spielfelder zeichnet SwiftUI (Abschnitt 4). Eine Android-Version wäre eine neue App (R6). |
| Game Center für das Online-Spiel | Game Center gibt es nur auf Apple-Geräten. Es läuft nicht im Simulator, daher braucht jeder Online-Test zwei echte Geräte mit zwei Apple-Konten. | Online-Spiele nur zwischen Apple-Geräten. Automatische Netzwerktests laufen stattdessen über Bonjour zwischen Simulatoren. |
| Party-Codes erst ab iOS 26 | Game-Center-Aktivitäten mit Party-Code (`GKGameActivity`) gibt es erst ab iOS 26. Ältere Geräte können einladen und zufällige Gegner finden. | Die Party-Code-Funktionen laufen nur hinter `#available(iOS 26.0, *)`. |
| Erlaubnis für das lokale Netzwerk | Spiele in der Nähe nutzen Bonjour. Der Spieler wird einmal um die Erlaubnis für das lokale Netzwerk gebeten. | Ohne die Erlaubnis ist kein Spiel in der Nähe möglich. Die App zeigt, wo sie sich erteilen lässt (Abschnitt 3.2). |
| Tick von 50 ms | Das Original rechnet 20 Ticks pro Sekunde. Die Neuauflage behält das bei, weil alle Geschwindigkeiten und Nachladezeiten in den Regeln in Ticks angegeben sind. | Spielschleife, Netzwerkprotokoll und Eingabeverzögerung zählen in Ticks zu 50 ms. |

## 2.2 Organisatorische Randbedingungen

| Randbedingung | Hintergrund | Konsequenz |
|---|---|---|
| Ein Entwickler, der mit einem KI-Assistenten arbeitet | Der gesamte Code ist mit Claude entstanden. Jede Regel muss im Code, in den Tests oder in `docs/` stehen. | Entscheidungen stehen als ADRs in Abschnitt 9, Regeln in `docs/SPEC.md`. |
| Kein eigener Server | Die Server des Originals von 2008 mussten gepatcht und neu gestartet werden. Die Studierenden, die sie gebaut hatten, waren nach dem Semester weg. Die Neuauflage muss ohne einen Dienst auskommen, den jemand pflegen muss. | Ein Gerät jeder Runde ist Host (ADR-1). Alle Geräte berechnen das Spiel selbst (ADR-2). |
| Kostenlose App ohne Werbung und Tracking | Der App Store führt CreepSmash als App ohne Datenerhebung. | Keine Analysewerkzeuge. Netzwerkprobleme lassen sich nur mit dem Netzwerkprotokoll der Testversionen untersuchen (Abschnitt 8.10). |
| Wenige App-Store-Veröffentlichungen | Jede Veröffentlichung geht durch Apples Prüfung. Änderungen werden gebündelt. Testversionen gehen an TestFlight. | Unfertige Funktionen bleiben bis zu einer Veröffentlichung hinter Funktionsschaltern verborgen (Abschnitt 8.8). |
| Tests auf dem Mac des Entwicklers | `./build.sh` führt die Kern-Tests aus und baut die App. `./build.sh duo` und `./build.sh quad` lassen zwei bis vier Simulatoren über das lokale Netz gegeneinander spielen. | Der Kern muss ohne Gerät und ohne Simulator laufen (ADR-4). |

## 2.3 Konventionen und rechtliche Randbedingungen

| Randbedingung | Hintergrund | Konsequenz |
|---|---|---|
| MIT-Lizenz für die Neuauflage | Das Original steht unter der GPLv3, die als unvereinbar mit dem App Store gilt. Die Autoren des Originals waren nicht erreichbar. Deshalb sind alle Grafiken, Töne, Musikstücke und Karten neu. Die Tests verwenden nur die Wegpunkte der Original-Karte „Blue“, um die Regeln zu prüfen. | Alle Assets entstehen durch Skripte in `tools/` (ADR-10, Abschnitt 8.12). |
| Schriften unter der SIL Open Font License | Press Start 2P und VT323 in der App, Orbitron für das Logo. | Die Lizenzdateien liegen neben den Schriften, in `CreepSmash/Fonts/` und `tools/logo/`. |
| Englisch im Repository | Code, Kommentare, Commit-Nachrichten und Dokumentation sind englisch. Diese Architekturdokumentation gibt es zusätzlich auf Deutsch. Die App selbst ist englisch und deutsch. | Jede Änderung dieser Dokumentation erfolgt in beiden Sprachen. |
| Versionsschema 1.M.P (Build B) | M ändert sich bei jeder Änderung, die das Netzwerkspiel mit älteren Versionen bricht, P zählt die Commits innerhalb von M (siehe Abschnitt 8.7). | Geräte mit verschiedenem M spielen nie miteinander (Q10 in Abschnitt 10). |
