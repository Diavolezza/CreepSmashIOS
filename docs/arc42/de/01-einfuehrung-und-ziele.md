# 1 Einführung und Ziele

## 1.1 Aufgabenstellung

CreepSmash ist ein Tower-Defense-Spiel für mehrere Spieler auf iPhone, iPad und Mac. Jeder Spieler hat ein
Spielfeld aus 16 × 16 Feldern mit demselben Weg. Creeps laufen ihn entlang. Erreicht ein Creep das Ende,
verliert der Besitzer des Spielfelds ein Leben. Credits fließen in:

- Türme auf dem eigenen Spielfeld, die auf Creeps schießen
- Creeps für den nächsten Spieler, die das Einkommen des Absenders dauerhaft erhöhen

Keine Leben mehr: ausgeschieden. Der letzte Spieler im Spiel gewinnt. Scheiden die letzten Spieler im selben
Tick aus, ist es unentschieden. Regeln und Werte folgen dem
Java-Original von 2008 ([`docs/SPEC.md`](../../SPEC.md)).

Ziele: das Spiel von 2008 wieder spielbar, kostenlos und ohne Werbung. Online-Spiele, die ohne Betrieb
laufen. Ein Beispiel für die Lehre in Softwarearchitektur und Green IT.

Wichtigste Funktionen:

| Funktion | Beschreibung |
|---|---|
| Spiel gegen den Computer | Eine Person gegen einen bis drei Computergegner (leicht, normal, schwer) auf einem Gerät |
| Online-Spiel | Zwei bis vier Personen über Game Center: Freunde einladen, zufällige Gegner (Suche endet nach 30 s) oder ein Code. Freie Plätze können Computer übernehmen. |
| Spiel in der Nähe | Zwei bis vier Personen im selben WLAN oder direkt zwischen Geräten, ohne Game Center |
| Später weiterspielen | Spiel gegen den Computer unterbrechen und fortsetzen, auch nach dem Schließen der App |
| Rekorde | Statistik, schnellste Siege, Erfolge auf dem Gerät, gespiegelt zu Game Center |
| Auswertung nach dem Spiel | Bewertung der Abwehr jedes Spielers mit Begriffen aus Green IT (Abwehrquote, Auslastung, Abwehranteil) |
| Eigene Karten | Editor, Testspiel, Teilen als Datei, Spielen in Runden mit Code oder Einladung |
| Zwei Sprachen | Englisch und Deutsch, umschaltbar auf dem Startbildschirm |

## 1.2 Qualitätsziele

Die fünf wichtigsten, nach Priorität:

| Priorität | Qualitätsziel | Begründung | Szenarien |
|---|---|---|---|
| 1 | Spielgefühl (Reaktionszeit) | Nie hängen, auch nicht selten. Ein Tipp wirkt nach etwa 0,2 bis 0,4 s, auch online. Spielgefühl vor Energiesparen. | Q1, Q2, Q8 |
| 2 | Fehlertoleranz gegenüber externen Eingaben | Alles von anderen Geräten, von Game Center, aus Bonjour oder aus Dateien wird vor der Verwendung geprüft. Falsche Daten: verworfene Nachricht oder getrennte Verbindung, nie ein Absturz. | Q6, Q9, Q15 |
| 3 | Konsistenz des Spielzustands | Alle Geräte berechnen genau dasselbe Spiel. Eine Abweichung wird innerhalb 1 s erkannt. | Q7, Q10, Q15 |
| 4 | Energieeffizienz | Wenig Akku in Menüs und im Spiel. Online kostet nur wenig mehr als gegen den Computer. | Q3, Q4, Q5, Q17 |
| 5 | Betrieb ohne Betreuung | Läuft über Jahre ohne Server, Betriebskosten oder jemanden, der einen Dienst pflegt. | Q14, Q16 |

Abschnitt 10 verfeinert sie zu Szenarien mit Messwerten.

## 1.3 Stakeholder

| Rolle | Erwartung |
|---|---|
| Spieler | Ein schnelles, faires Spiel mit Freunden oder allein. Kein eigenes Konto, keine Werbung, kein Tracking. |
| Entwickler und Betreuer (eine Person, Prof. Dr.-Ing. Gerhard Wanner) | Wenig Betriebsaufwand. Änderungen auf Simulatoren testbar. Klare Regeln, welche Versionen zusammen spielen. |
| Tester (Freunde und Familie mit TestFlight-Versionen) | Eine Möglichkeit, nach einem missglückten Spiel ein Netzwerkprotokoll zu schicken. |
| Lehrende und Studierende der HFT Stuttgart (Softwarearchitektur, Green IT) | Beispiel für Mehrspieler ohne Server und für Energiemessung auf einem Mobilgerät: Code, Messungen und Entscheidungen an einer Stelle. |
| Autoren des Originals (zehn Studierende, 2008) | Nennung in der App. Kein Code, keine Grafik und kein Ton von ihnen wird verwendet. |
| Apple (App-Store-Prüfung, Game Center) | Einhaltung der App Store Review Guidelines und der Datenschutzregeln. |
