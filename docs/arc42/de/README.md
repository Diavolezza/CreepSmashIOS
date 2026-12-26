# Architekturdokumentation von CreepSmash (arc42)

Architektur von CreepSmash für iOS, iPadOS und macOS nach der
[arc42-Vorlage](https://docs.arc42.org/home/). Eine Markdown-Datei je Abschnitt.

CreepSmash ist die Neuauflage eines Tower-Defense-Spiels für mehrere Spieler, das zehn Studierende 2008 in
Java geschrieben haben (Kurs *Informatikprojekt 2*, HFT Stuttgart). Die Neuauflage ist in Swift, kostenlos
im App Store und spielt online mit zwei bis vier Personen ohne eigenen Server.

## Architektur auf einen Blick

[![Architektur von CreepSmash: App, Spielkern CreepSmashCore und die Dienste von Apple](../images/architecture.de.svg)](https://diavolezza.github.io/creepsmash/architektur.html)

Auf der [interaktiven Seite](https://diavolezza.github.io/creepsmash/architektur.html) lassen sich die Bausteine anklicken. Dort stehen Erklärungen und
Links zum Code.

Die grünen Pfeile zeigen den Ablauf eines Spiels. Der Warteraum gehört im Bild zum `Matchmaker`, sein Code liegt
in `CreepSmashCore`. Nicht im Bild sind Ton, Musik, die Online-Prüfung und `tools/`. Einzelheiten stehen in
Abschnitt 5.

## Abschnitte

| Nr. | Abschnitt | Inhalt in Kürze |
|---|---|---|
| 1 | [Einführung und Ziele](01-einfuehrung-und-ziele.md) | Was die App leistet, die fünf wichtigsten Qualitätsziele, Stakeholder |
| 2 | [Randbedingungen](02-randbedingungen.md) | Apple-Plattformen, ein Entwickler, kein Server, Lizenzen |
| 3 | [Kontextabgrenzung](03-kontextabgrenzung.md) | Spieler, Game Center, CloudKit, App Store, andere Geräte in der Nähe |
| 4 | [Lösungsstrategie](04-loesungsstrategie.md) | Deterministischer Kern, Lockstep, ein Host-Gerät statt eines Servers |
| 5 | [Bausteinsicht](05-bausteinsicht.md) | Swift-Paket `CreepSmashCore` und die App darum herum |
| 6 | [Laufzeitsicht](06-laufzeitsicht.md) | Spielschleife, Online-Spiel, Host-Übergabe, Fortsetzen eines gespeicherten Spiels |
| 7 | [Verteilungssicht](07-verteilungssicht.md) | Geräte, App Store, TestFlight, GitHub Pages |
| 8 | [Querschnittliche Konzepte](08-querschnittliche-konzepte.md) | Determinismus, Eingabeprüfung, Energie, Versionen, Dienste, Schichten und Muster |
| 9 | [Architekturentscheidungen](09-architekturentscheidungen.md) | Elf kurze ADRs |
| 10 | [Qualitätsanforderungen](10-qualitaetsanforderungen.md) | Qualitätsbaum und Szenarien mit Messwerten |
| 11 | [Risiken und technische Schulden](11-risiken-und-technische-schulden.md) | Bekannte Grenzen und offene Punkte |
| 12 | [Glossar](12-glossar.md) | Begriffe aus dem Spiel und aus dem Code |

## Quellen

Code in diesem Repository, [`docs/SPEC.md`](../../SPEC.md) (Regeln und Werte),
[`docs/energy.md`](../../energy.md) (Energiemessungen), Netzwerkprotokolle der Testspiele im November 2026.
Einzelmessungen sind als solche gekennzeichnet.

## Diagramme

Alle Diagramme in den Abschnitten sind [Mermaid](https://mermaid.js.org/)-Blöcke, die GitHub direkt zeichnet. Zum Ändern den
Text im `mermaid`-Block bearbeiten. Der [Mermaid Live Editor](https://mermaid.live/) zeigt das Ergebnis
beim Tippen. Kein weiteres Werkzeug nötig.

Das Überblicksbild oben ist mit [Archify](https://github.com/tt-a1i/archify) aus
[`architecture.de.json`](../images/architecture.de.json) erzeugt. **Nach größeren Umbauten der App muss es neu
erzeugt werden**, wenn Bausteine oder Verbindungen im Bild nicht mehr stimmen. Die Anleitung steht in
[`images/README.md`](../images/README.md).

Bezeichner aus dem Code (Klassen, Methoden, Nachrichten) bleiben in beiden Sprachfassungen englisch.
