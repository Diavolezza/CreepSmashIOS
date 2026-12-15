# Architekturdokumentation von CreepSmash (arc42)

Dieser Ordner beschreibt die Architektur von CreepSmash für iOS, iPadOS und macOS. Er folgt Abschnitt für
Abschnitt der [arc42-Vorlage](https://docs.arc42.org/home/). Jeder Abschnitt ist eine Markdown-Datei.

CreepSmash ist die Neuauflage eines Tower-Defense-Spiels für mehrere Spieler, das zehn Studierende 2008 im
Kurs *Informatikprojekt 2* an der HFT Stuttgart in Java geschrieben haben. Die Neuauflage ist in Swift
geschrieben, kostenlos im App Store und spielt online mit zwei bis vier Personen ohne eigenen Server.

## Abschnitte

| Nr. | Abschnitt | Inhalt in Kürze |
|---|---|---|
| 1 | [Einführung und Ziele](01-einfuehrung-und-ziele.md) | Was die App leistet, die fünf wichtigsten Qualitätsziele, Stakeholder |
| 2 | [Randbedingungen](02-randbedingungen.md) | Apple-Plattformen, ein Entwickler, kein Server, Lizenzen |
| 3 | [Kontextabgrenzung](03-kontextabgrenzung.md) | Spieler, Game Center, App Store, andere Geräte in der Nähe |
| 4 | [Lösungsstrategie](04-loesungsstrategie.md) | Deterministischer Kern, Lockstep, ein Host-Gerät statt eines Servers |
| 5 | [Bausteinsicht](05-bausteinsicht.md) | Swift-Paket `CreepSmashCore` und die App darum herum |
| 6 | [Laufzeitsicht](06-laufzeitsicht.md) | Spielschleife, Online-Spiel, Host-Übergabe, Fortsetzen eines gespeicherten Spiels |
| 7 | [Verteilungssicht](07-verteilungssicht.md) | Geräte, App Store, TestFlight, GitHub Pages |
| 8 | [Querschnittliche Konzepte](08-querschnittliche-konzepte.md) | Determinismus, Prüfung externer Eingaben, Energie, Lokalisierung, Versionen |
| 9 | [Architekturentscheidungen](09-architekturentscheidungen.md) | Zehn kurze ADRs |
| 10 | [Qualitätsanforderungen](10-qualitaetsanforderungen.md) | Qualitätsbaum und Szenarien mit Messwerten |
| 11 | [Risiken und technische Schulden](11-risiken-und-technische-schulden.md) | Bekannte Grenzen und offene Punkte |
| 12 | [Glossar](12-glossar.md) | Begriffe aus dem Spiel und aus dem Code |

## Quellen

Der Inhalt stammt aus dem Code in diesem Repository, aus [`docs/SPEC.md`](../../SPEC.md) (Regeln und
Werte), aus [`docs/energy.md`](../../energy.md) (Energiemessungen) und aus den Netzwerkprotokollen der
Testspiele im November 2026. Einzelmessungen sind als solche gekennzeichnet.

## Diagramme

Alle Diagramme sind [Mermaid](https://mermaid.js.org/)-Blöcke in den Markdown-Dateien. GitHub zeichnet sie
direkt. Um ein Diagramm zu ändern, bearbeitet man den Text im `mermaid`-Block. Der
[Mermaid Live Editor](https://mermaid.live/) zeigt das Ergebnis schon beim Tippen. Die meisten Diagramme
sind Flussdiagramme (`flowchart`) und Sequenzdiagramme (`sequenceDiagram`). Ein weiteres Werkzeug ist
nicht nötig.

Bezeichner aus dem Code (Klassen, Methoden, Nachrichten) bleiben in beiden Sprachfassungen englisch.
