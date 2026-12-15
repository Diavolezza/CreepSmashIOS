# 4 Lösungsstrategie

Die Tabelle verbindet jedes Qualitätsziel aus Abschnitt 1.2 mit dem Ansatz, der es erreicht. Abschnitt 9
erklärt die Entscheidungen im Einzelnen.

| Qualitätsziel | Ansatz | Details |
|---|---|---|
| Betrieb ohne Betreuung | Kein Server. Die Geräte der Spieler berechnen das Spiel, Game Center findet die Spieler und überträgt die Nachrichten. Ein Gerät jeder Runde ist der Host und leitet die Nachrichten der anderen weiter. | ADR-1, ADR-5 |
| Konsistenz | Lockstep: Jedes Gerät berechnet das ganze Spiel. Über das Netz gehen nur Befehle, jeweils mit dem Tick, in dem sie wirken. | ADR-2 |
| Konsistenz | Der Spielkern rechnet nur mit ganzen Zahlen. Alle 20 Ticks vergleichen die Geräte eine Prüfsumme des Spielzustands. | ADR-3, Abschnitt 8.1 |
| Spielgefühl | Jedes Gerät sendet in jedem Tick ein Bündel (20 pro Sekunde), auch ein leeres. Die Eingabeverzögerung richtet sich nach dem gemessenen Rundlauf und beträgt höchstens 8 Ticks (0,4 s). | ADR-6 |
| Spielgefühl | Verlässt der Host das Spiel, übernimmt ein anderes Gerät. Für die anderen geht das Spiel weiter. | ADR-7 |
| Fehlertoleranz | Postels Gesetz: Jeder Wert von außen wird vor der Verwendung geprüft. Ungültige Befehle werden auf jedem Gerät gleich verworfen. | Abschnitt 8.2 |
| Energieeffizienz | Erst messen, dann ändern. Wo sich das Bild langsam bewegt, sinkt die Bildrate. Teure Arbeit wie die lokalisierten Knopftexte wird zwischengespeichert. | Abschnitt 8.4 |
| Testbarkeit | Der Spielkern ist ein Swift-Paket ohne Oberfläche (`CreepSmashCore`). Er läuft mit `swift test` auf einem Mac. Simulatoren spielen über das lokale Netz gegeneinander. | ADR-4, Abschnitt 8.8 |

## Technologieentscheidungen

| Bereich | Wahl | Grund |
|---|---|---|
| Sprache und Oberfläche | Swift, SwiftUI | Nativ auf allen Apple-Plattformen. Eine Codebasis für iPhone, iPad und Mac. |
| Spielschleife | `CADisplayLink`, fester Tick von 50 ms mit Akkumulator | Bildrate und Spieltick sind unabhängig. Die Anzeige interpoliert die Positionen der Creeps zwischen zwei Ticks. |
| Zeichnen | SwiftUI `Canvas` in `TimelineView`, Sprites aus dem Asset-Katalog | Für ein 2D-Spielfeld aus 16 × 16 Feldern braucht es keine Spiele-Engine. |
| Ton | `AVAudioEngine` mit Peak Limiter | Bis zu zehn Effekte gleichzeitig ohne Übersteuerung. |
| Online | GameKit (`GKMatch`, `GKGameActivity`) | Kostenlos, Teil jedes Apple-Kontos, erledigt die NAT-Traversierung. |
| In der Nähe | Network-Framework mit Bonjour | Funktioniert ohne Game Center und ohne Internet. |
| Speicherung | `UserDefaults` (Rekorde, Einstellungen), Dateien in Application Support (gespeichertes Spiel, eigene Karten), Caches (Kartenbilder) | Kleine Datenmengen, keine Datenbank nötig. |

## Organisation

- Die Regeln des Originals stehen in [`docs/SPEC.md`](../../SPEC.md), zusammen mit jeder bewussten
  Abweichung. Die Tests prüfen die Regeln gegen bekannte Werte des Originals.
- Grafiken, Töne, Musik, Karten und das App-Icon erzeugen Python-Skripte in `tools/`. Wer ein Sprite ändern
  will, ändert das Skript und lässt es neu laufen.
- `./build.sh` ist der einzige Einstieg für Tests, Builds, Spiele mit mehreren Simulatoren und Commits. Das
  Skript setzt auch die Versionsnummern (Abschnitt 8.6).
