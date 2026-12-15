# 6 Laufzeitsicht

Die Szenarien sind so gewählt, dass sie die Entscheidungen aus Abschnitt 9 im Ablauf zeigen: die Spielschleife, den Start eines Online-Spiels, einen Lockstep-Tick mit Host, zwei Arten von
Verbindungsende sowie das Fortsetzen eines gespeicherten Spiels.

## 6.1 Spielschleife auf einem Gerät

`GameController` läuft auf dem Main Thread. Ein `CADisplayLink` ruft ihn bei jeder Bildwiederholung auf
(60 Hz, im Stromsparmodus 30 Hz). Das Spiel selbst rückt in festen Ticks von 50 ms vor.

```mermaid
sequenceDiagram
    participant DL as CADisplayLink
    participant GC as GameController
    participant M as Match
    participant G as Game
    participant FX as EffectStore und SoundManager

    DL->>GC: frame(timestamp)
    GC->>GC: accumulator += vergangene Zeit (höchstens 0,25 s)
    loop solange accumulator >= 50 ms, höchstens 5 Ticks
        GC->>GC: Positionen der Creeps merken (für die Interpolation)
        GC->>M: advance()
        alt Befehle aller Spieler für diesen Tick sind da
            M->>G: step()
            G-->>GC: Ereignisse (Schuss, Creep zerstört, Leben verloren …)
            GC->>FX: Effekte und Töne zu den Ereignissen
        else Warten auf ein anderes Gerät
            M-->>GC: false
            GC->>GC: accumulator = 0, nach 0,5 s „Warte auf …“ anzeigen
        end
    end
    GC->>GC: HUD aktualisieren, alle 30 s Spielzeit speichern
    Note over GC: BoardView zeichnet zwischen zwei Ticks<br/>mit interpolierten Positionen der Creeps
```

Die Grenze von fünf Ticks pro Bild verhindert, dass ein langsames Bild ein langes Aufholen auslöst. Nach
einem Stocken geht das Spiel im normalen Tempo weiter, statt zu rasen.

## 6.2 Start eines Online-Spiels über Game Center

Spieler A lädt einen Freund ein. Das Gerät von Spieler A eröffnet die Runde und wird Host.

```mermaid
sequenceDiagram
    actor A as Spieler A (lädt ein)
    participant AppA as CreepSmash A
    participant GK as Game Center
    participant AppB as CreepSmash B
    actor B as Spieler B

    A->>AppA: Online, Freund einladen, Karte wählen
    AppA->>GK: GKMatchRequest (playerGroup = Protokollversion)
    GK-->>B: Einladung
    B->>AppB: annehmen
    GK-->>AppA: GKMatch
    GK-->>AppB: GKMatch
    Note over AppA,AppB: GameCenterSession wartet, bis alle Spieler<br/>verbunden sind (höchstens 30 s)
    AppA->>AppB: MeshLink claim: A eröffnet die Runde
    AppB->>AppA: MeshLink claim: B eröffnet nicht
    Note over AppA,AppB: beide bestimmen A als Host,<br/>ohne weitere Nachrichten
    AppB->>AppA: hello(protocolVersion, name)
    AppA->>AppB: lobby(seats)
    A->>AppA: freie Plätze an Computer geben, starten
    AppA->>AppB: welcome(MatchSetup, player 1)
    Note over AppA,AppB: beide erzeugen NetworkMatch und Game mit<br/>derselben Karte, denselben Regeln, Namen und Startwerten
```

Das Setup enthält Karte, Regeln, Namen, die Computerplätze und den Startwert der Computergegner. Gäste
prüfen jeden Wert daraus (`Rules.isPlausible`, `MatchSetup.cleanName`), bevor sie ihn verwenden.

Eine Runde in der Nähe nutzt dieselben Warteraum-Nachrichten über TCP. Nur die Suche ist anders: Der Host
meldet einen Bonjour-Dienst mit dem Code im Namen an, die Gäste suchen danach.

## 6.3 Ein Lockstep-Tick mit drei Personen

Spieler 0 ist der Host. Die Gäste sind nur mit dem Host verbunden. Jedes Gerät sendet pro Tick ein Bündel:
„meine Befehle bis Tick T“. Die meisten Bündel sind leer.

```mermaid
sequenceDiagram
    participant G1 as Gast 1
    participant H as Host (Spieler 0)
    participant G2 as Gast 2

    Note over G1: Spieler tippt „Turm bauen“ in Tick 100,<br/>Eingabeverzögerung 5 Ticks
    G1->>H: inputs(upTo 105, [Turm bauen in Tick 105])
    H->>G2: leitet das Bündel von Gast 1 weiter
    H->>G1: inputs(upTo 105, [])
    H->>G2: inputs(upTo 105, [])
    G2->>H: inputs(upTo 105, [])
    H->>G1: leitet das Bündel von Gast 2 weiter
    Note over G1,G2: jedes Gerät rechnet Tick 105, sobald es die<br/>Bündel aller Menschen im Spiel hat
    Note over G1,G2: alle führen „Turm bauen“ in Tick 105 aus<br/>und prüfen Credits und Feld gleich
```

Jedes Gerät wählt seine Eingabeverzögerung selbst aus dem Rundlauf, den es misst (Ping und Pong in den
Bündeln). Zu zweit nimmt es den halben Rundlauf, ab drei Personen den ganzen, weil Nachrichten zwischen
Gästen über den Host laufen. Die Verzögerung beträgt mindestens 4 und höchstens 8 Ticks. In den
Testspielen waren es 4 bis 5 Ticks (0,2 bis 0,25 s).

Alle 20 Ticks enthalten die Bündel eine Prüfsumme des Spielzustands. Weicht die Prüfsumme eines Gasts von
der des Hosts ab, sendet der Host `desynced`. Das Spiel hält dann auf allen Geräten an.

## 6.4 Die Verbindung zum letzten Gegner reißt ohne Abmeldung ab

Ohne Server erkennen beide Geräte nur, dass das andere weg ist. Jedes würde die Aufgabe des anderen werten
und einen Sieg anzeigen. In einer Game-Center-Runde gewinnt deshalb das Gerät, das durchgehend online war.

```mermaid
sequenceDiagram
    participant A as Gerät A (online)
    participant B as Gerät B (Netz weg)
    participant CC as ConnectionCheck auf A
    participant Apple as www.apple.com

    B--xA: Verbindung reißt ab
    A->>A: NetworkMatch-Status connectionLost, Spiel steht
    A->>CC: war dieses Gerät online?
    CC->>CC: kein Netzausfall und keine Zeit<br/>im Hintergrund in den letzten 60 s?
    CC->>Apple: GET /library/test/success.html
    Apple-->>CC: 200, erwarteter Inhalt
    CC-->>A: online
    A->>A: opponentsGone(): B gibt auf, A gewinnt
    Note over B: B hat kein Netz oder war im Hintergrund:<br/>die Runde endet auf B ohne Sieger
```

In einer Runde in der Nähe entfällt die Prüfung. Beide Geräte sind dann meist online, die Prüfung würde
nicht zeigen, wer den Abbruch verursacht hat. Diese Runde endet ohne Sieger.

## 6.5 Host-Übergabe

Der Host verlässt das Spiel, während noch mindestens zwei andere Menschen spielen. Das Spiel hält auf allen
Geräten an, mit der Meldung „… ist weg, die Verbindung wird neu aufgebaut“.

```mermaid
sequenceDiagram
    participant H as Alter Host (Spieler 0)
    participant N as Spieler 1 (neuer Host)
    participant G as Spieler 2

    H--xN: Verbindung verloren
    H--xG: Verbindung verloren
    Note over N,G: der Mensch mit der kleinsten Spielernummer<br/>in der Runde übernimmt
    N->>N: CS8-M-K7QX2-1 anmelden (in der Nähe, Code K7QX2)<br/>oder auf dem Übergabekanal warten (Game Center)
    G->>N: verbinden (ein Kandidat, der in 6 s nicht erreichbar ist, wird übersprungen)
    G->>N: resync(nächster Tick, Pakete der letzten 200 Ticks)
    N->>N: Pakete aller Geräte zusammenführen
    N->>G: resume(fehlende Pakete, H scheidet in Tick T aus)
    Note over N,G: 3 s Countdown, dann gehen beide<br/>vom selben Stand aus weiter
```

Tick T liegt nach dem letzten Tick, für den irgendein Gerät ein Paket des alten Hosts hat. Er liegt nie vor
einem Tick, den ein Gerät schon gerechnet hat. Ein Gerät, das innerhalb von 12 s niemanden findet, beendet
die Runde für sich und gewinnt nicht. Rollen und Zeitgrenzen einer Übergabe sind ein Zustandsautomat
(Abschnitt 8.4).

## 6.6 Fortsetzen eines gespeicherten Spiels

Ein Spiel gegen den Computer wird bei jeder Pause, alle 30 Sekunden und mit „Später weiterspielen“
gespeichert. Gespeichert werden nur das Setup und die Eingaben des Spielers.

```mermaid
sequenceDiagram
    actor P as Spieler
    participant Menu as MenuView
    participant Store as SavedGameStore
    participant LM as LocalMatch
    participant G as Game

    P->>Menu: Spiel fortsetzen
    Menu->>Store: load()
    Store-->>Menu: SavedGame (Simulationsversion, Karte, Regeln, Startwert, Eingaben)
    Menu->>LM: LocalMatch(restoring: saved)
    alt andere Simulationsversion oder unbekannte Karte
        LM-->>Menu: nil, das gespeicherte Spiel wird verworfen
    else gleiche Version
        loop bis zum gespeicherten Tick
            LM->>LM: issue() mit den Eingaben dieses Ticks
            LM->>G: advance(): die Bots berechnen dieselben Befehle wie zuvor, step()
        end
        LM-->>P: Spiel erscheint pausiert im gespeicherten Stand
    end
```

`build.sh` baut die App auch zum Debuggen mit `SWIFT_OPTIMIZATION_LEVEL=-O`. Das Nachspielen eines langen
Spiels dauert deshalb nur einen Moment.
