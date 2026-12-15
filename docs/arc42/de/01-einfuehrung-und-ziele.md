# 1 Einführung und Ziele

## 1.1 Aufgabenstellung

CreepSmash ist ein Tower-Defense-Spiel für mehrere Spieler auf iPhone, iPad und Mac. Jeder Spieler hat ein
Spielfeld aus 16 × 16 Feldern mit demselben Weg darauf. Creeps laufen den Weg entlang. Erreicht ein Creep
das Ende, verliert der Besitzer des Spielfelds ein Leben. Die Spieler geben ihre Credits auf zwei Arten
aus:

- Sie bauen Türme auf dem eigenen Spielfeld und rüsten sie auf. Die Türme schießen auf die Creeps.
- Sie schicken Creeps auf das Spielfeld des nächsten Spielers. Jeder geschickte Creep erhöht das Einkommen
  des Absenders bis zum Ende des Spiels.

Wer keine Leben mehr hat, scheidet aus. Der letzte Spieler im Spiel gewinnt.

Die Neuauflage übernimmt Regeln und Werte des Java-Originals von 2008 (siehe
[`docs/SPEC.md`](../../SPEC.md)). Die wichtigsten Funktionen:

| Funktion | Beschreibung |
|---|---|
| Spiel gegen den Computer | Eine Person gegen einen bis drei Computergegner (leicht, normal, schwer) auf einem Gerät |
| Online-Spiel | Zwei bis vier Personen über Game Center: Freunde einladen, zufällige Gegner finden oder einen Code teilen. Freie Plätze können Computer übernehmen |
| Spiel in der Nähe | Zwei bis vier Personen im selben WLAN oder direkt zwischen Geräten in der Nähe, ohne Game Center |
| Später weiterspielen | Ein Spiel gegen den Computer lässt sich unterbrechen und fortsetzen, auch nachdem die App geschlossen wurde |
| Rekorde | Statistik, schnellste Siege und Erfolge auf dem Gerät, gespiegelt in Bestenlisten und Erfolge von Game Center |
| Auswertung nach dem Spiel | Bewertung der Abwehr jedes Spielers mit Begriffen aus Green IT (Abwehrquote, Auslastung, Abwehranteil) |
| Eigene Karten | Karteneditor, Testspiel, Teilen von Karten als Datei, Spielen in Runden mit Code oder Einladung |
| Zwei Sprachen | Englisch und Deutsch, umschaltbar auf dem Startbildschirm |

## 1.2 Qualitätsziele

Die fünf wichtigsten Qualitätsziele, nach Priorität geordnet:

| Priorität | Qualitätsziel | Begründung | Szenarien |
|---|---|---|---|
| 1 | Spielgefühl (Reaktionszeit) | Das Spiel darf nie hängen, auch nicht selten. Ein Tipp auf einen Turm- oder Creep-Knopf wirkt nach etwa 0,2 bis 0,4 Sekunden, auch im Online-Spiel. Stehen Spielgefühl und Energiesparen gegeneinander, hat das Spielgefühl Vorrang. | Q1, Q2, Q8 |
| 2 | Fehlertoleranz gegenüber externen Eingaben | Alles von anderen Geräten, von Game Center, aus Bonjour oder aus Dateien wird vor der Verwendung geprüft. Falsche Daten führen zu einer verworfenen Nachricht oder einer getrennten Verbindung, nie zu einem Absturz. | Q6, Q9, Q15 |
| 3 | Konsistenz des Spielzustands | Alle Geräte eines Online-Spiels berechnen genau dasselbe Spiel. Eine Abweichung wird innerhalb einer Sekunde erkannt. | Q7, Q10, Q15 |
| 4 | Energieeffizienz | Die App braucht wenig Akku, in den Menüs wie im Spiel. Ein Online-Spiel kostet nur wenig mehr Energie als ein Spiel gegen den Computer. | Q3, Q4, Q5 |
| 5 | Betrieb ohne Betreuung | Das Spiel läuft über Jahre ohne Server, ohne Betriebskosten und ohne dass jemand einen Dienst patchen oder neu starten muss. | Q14, Q16 |

Abschnitt 10 verfeinert diese Ziele zu Szenarien mit Messwerten.

## 1.3 Stakeholder

| Rolle | Erwartung |
|---|---|
| Spieler | Ein schnelles, faires Spiel mit Freunden oder allein. Kein eigenes Konto, keine Werbung, kein Tracking. |
| Entwickler und Betreuer (eine Person, Prof. Dr.-Ing. Gerhard Wanner) | Wenig Aufwand für den Betrieb. Änderungen, die sich auf Simulatoren testen lassen. Klare Regeln, welche Versionen miteinander spielen. |
| Tester (Freunde und Familie mit TestFlight-Versionen) | Eine Möglichkeit, nach einem missglückten Spiel ein Netzwerkprotokoll zu schicken. |
| Lehrende und Studierende der HFT Stuttgart (Softwarearchitektur, Green IT) | Ein Beispiel für Mehrspieler ohne Server und für Energiemessung auf einem Mobilgerät, mit Code, Messungen und Entscheidungen an einer Stelle. |
| Autoren des Originals (zehn Studierende, 2008) | Nennung in der App. Kein Code, keine Grafik und kein Ton von ihnen wird verwendet. |
| Apple (App-Store-Prüfung, Game Center) | Einhaltung der App Store Review Guidelines und der Datenschutzregeln. |
