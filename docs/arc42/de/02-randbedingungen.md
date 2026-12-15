# 2 Randbedingungen

## 2.1 Technische Randbedingungen

| Randbedingung | Hintergrund | Konsequenz |
|---|---|---|
| iOS und iPadOS ab 17, Mac als „Designed for iPad“ | Der Mac führt die iPad-App unverändert auf Apple Silicon aus. Kein macOS-Target. | Kein Code speziell für macOS. Oberfläche muss mit Maus und Tastatur funktionieren. Neuere APIs brauchen eine Verfügbarkeitsprüfung. |
| Swift und SwiftUI, Xcode ab 16 | Nativ: geringster Energiebedarf, voller Zugriff auf GameKit und Network-Framework. | Keine Spiel-Engine, Spielfelder zeichnet SwiftUI (Abschnitt 4). Android wäre eine neue App (R6). |
| Game Center für das Online-Spiel | Nur Apple-Geräte, nicht im Simulator. Online-Tests brauchen zwei echte Geräte und zwei Apple-Konten. | Online-Spiele nur zwischen Apple-Geräten. Automatische Netzwerktests über Bonjour zwischen Simulatoren. |
| Party-Codes erst ab iOS 26 | `GKGameActivity` gibt es ab iOS 26. Ältere Geräte können einladen und zufällige Gegner finden. | Party-Code-Funktionen nur hinter `#available(iOS 26.0, *)`. |
| Erlaubnis für das lokale Netzwerk | Bonjour braucht die einmalige Erlaubnis des Spielers. | Ohne sie kein Spiel in der Nähe. Die App zeigt, wo sie sich erteilen lässt (Abschnitt 3.2). |
| Tick von 50 ms | Das Original rechnet 20 Ticks pro Sekunde. Alle Geschwindigkeiten und Nachladezeiten der Regeln sind in Ticks. | Spielschleife, Protokoll und Eingabeverzögerung zählen in Ticks zu 50 ms. |

## 2.2 Organisatorische Randbedingungen

| Randbedingung | Hintergrund | Konsequenz |
|---|---|---|
| Ein Entwickler, der mit einem KI-Assistenten arbeitet | Gesamter Code mit Claude entstanden. Jede Regel muss in Code, Tests oder `docs/` stehen. | Entscheidungen als ADRs (Abschnitt 9), Regeln in `docs/SPEC.md`. |
| Kein eigener Server | Die Server von 2008 brauchten Patches und Neustarts, ihre Entwickler gingen nach dem Semester. Kein Dienst darf Pflege brauchen. | Ein Gerät je Runde ist Host (ADR-1). Alle Geräte berechnen das Spiel (ADR-2). |
| Kostenlose App ohne Werbung und Tracking | App Store: keine Daten erhoben. | Keine Analysewerkzeuge. Netzwerkprobleme nur über das Netzwerkprotokoll der Testversionen (Abschnitt 8.10). |
| Wenige App-Store-Veröffentlichungen | Jede Veröffentlichung geht durch Apples Prüfung. Änderungen gebündelt, Testversionen über TestFlight. | Unfertiges bleibt bis zur Veröffentlichung hinter Funktionsschaltern (Abschnitt 8.8). |
| Tests auf dem Mac des Entwicklers | `./build.sh`: Kern-Tests und App-Build. `duo`, `quad`, `scenario`: zwei bis vier Simulatoren spielen über das lokale Netz. | Der Kern muss ohne Gerät und Simulator laufen (ADR-4). |

## 2.3 Konventionen und rechtliche Randbedingungen

| Randbedingung | Hintergrund | Konsequenz |
|---|---|---|
| MIT-Lizenz für die Neuauflage | Original unter GPLv3, gilt als unvereinbar mit dem App Store. Autoren nicht erreichbar. Daher sind alle Grafiken, Töne, Musik und Karten neu. Tests nutzen nur die Wegpunkte der Original-Karte „Blue“. | Alle Assets entstehen durch Skripte in `tools/` (ADR-10, Abschnitt 8.12). |
| Schriften unter der SIL Open Font License | Press Start 2P und VT323 in der App, Orbitron für das Logo. | Die Lizenzdateien liegen neben den Schriften, in `CreepSmash/Fonts/` und `tools/logo/`. |
| Englisch im Repository | Code, Kommentare, Commits, Doku englisch. Diese Dokumentation auch deutsch, die App zweisprachig. | Jede Änderung dieser Dokumentation in beiden Sprachen. |
| Versionsschema 1.M.P (Build B) | M ändert sich, wenn das Netzwerkspiel bricht. P zählt die Commits innerhalb von M (Abschnitt 8.7). | Verschiedenes M spielt nie zusammen (Q10). |
