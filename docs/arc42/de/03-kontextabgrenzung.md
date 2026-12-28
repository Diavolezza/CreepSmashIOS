# 3 Kontextabgrenzung

## 3.1 Fachlicher Kontext

```mermaid
flowchart LR
    player([Spieler])
    friend([Mitspieler])
    dev([Entwickler])

    cs[["CreepSmash-App<br/>(auf jedem Gerät)"]]

    gc[Game Center]
    ck[CloudKit]
    store[App Store und TestFlight]
    files[Dateien, AirDrop, Nachrichten, Mail]
    pages[Support- und Datenschutzseite<br/>auf GitHub Pages]

    player -- "tippt, spielt, lädt ein" --> cs
    cs -- "Spielfelder, Ton, Ergebnisse" --> player
    friend <-- "dasselbe Spiel auf dem eigenen Gerät" --> cs
    cs <-- "Anmeldung, Spielersuche, Nachrichten,<br/>Bestenlisten, Erfolge" --> gc
    cs <-- "Spieler online, Suchende" --> ck
    store -- "Installation und Updates" --> cs
    cs <-- "Kartendateien (.creepmap)" --> files
    cs -- "Netzwerkprotokoll<br/>(nur Testversionen)" --> dev
    dev -- "Versionen" --> store
    player -. "Hilfe, Datenschutzerklärung" .-> pages
```

| Partner | Eingabe an CreepSmash | Ausgabe von CreepSmash |
|---|---|---|
| Spieler | Tipps auf Knöpfe und Felder, Name, Karte und Gegner | Spielfelder, Ton, Musik, Ergebnisse, Auswertung |
| Mitspieler | Ihre Befehle, über ihre eigene CreepSmash-App | Die eigenen Befehle |
| Game Center | Angemeldeter Spieler, gefundene Gegner, Nachrichten der anderen, Stand der Erfolge | Spielanfragen, Nachrichten, Punkte, Erfolge |
| CloudKit | Einträge der anderen geöffneten Apps | Anonymer Eintrag, solange die App geöffnet ist |
| App Store und TestFlight | Die App und ihre Updates | keine |
| Dateien, AirDrop, Nachrichten, Mail | Empfangene Kartendateien | Geteilte Kartendateien; Netzwerkprotokoll (Testversionen) |
| GitHub Pages | keine | keine. Der App-Store-Eintrag verlinkt auf die Supportseite und die Datenschutzerklärung |

Nicht Teil von CreepSmash: ein eigener Server (das Original von 2008 hatte einen, ADR-1), Wiedereinstieg in
eine laufende Runde (R3), Spiele mit Android-Geräten (R6).

## 3.2 Technischer Kontext

```mermaid
flowchart LR
    subgraph device["Gerät A (iPhone, iPad oder Mac)"]
        app[CreepSmash]
    end
    subgraph other["Gerät B, C, D"]
        app2[CreepSmash]
    end
    gc[(Game Center)]
    ck[(CloudKit)]
    apple[(www.apple.com)]

    app <-- "GameKit: GKMatch, Modus .reliable" --> gc
    gc <-- "GameKit" --> app2
    app <-- "öffentliche Datenbank,<br/>Eintrag alle 30 s" --> ck
    app <-- "TCP über Bonjour<br/>_creepsmash._tcp" --> app2
    app -- "HTTPS-GET einer Testseite,<br/>nur nach Verbindungsabbruch" --> apple
```

| Kanal | Technik | Inhalt |
|---|---|---|
| Online-Spiel | GameKit `GKMatch`, `sendData(..., dataMode: .reliable)` | `NetMessage` als JSON. Game Center stellt die Nachrichten vollständig und in der richtigen Reihenfolge zu. Geräte treffen nur auf Geräte mit derselben Protokollversion (`playerGroup`). |
| Spiel in der Nähe | Network-Framework: `NWListener`, `NWBrowser`, `NWConnection` (TCP), Bonjour-Dienst `_creepsmash._tcp` | Dieselbe `NetMessage` als JSON, jeweils mit einer 4-Byte-Länge davor. Nachrichten über 1 MB trennen die Verbindung. |
| Suche in der Nähe | Bonjour-Dienstname und TXT-Eintrag | `CS<Protokoll>-Q-<id>` (schnelles Spiel), `CS<Protokoll>-C-<Code>` (Runde mit Code), `CS<Protokoll>-M-<Code>-<Spieler>` (Host-Übergabe). TXT: Name des Hosts, Karte, Plätze. |
| Online-Anzeige (ADR-12) | CloudKit, öffentliche Datenbank im Container `iCloud.de.wanner-it.creepsmash.game` | Ein Eintrag `Presence` je geöffneter App: zufällige ID (bei jedem Start neu), Zeit, Protokollversion, Suche nach zufälligen Gegnern. Erneuert alle 30 s, beim Verlassen gelöscht. Es zählen Einträge derselben Protokollversion aus den letzten 90 s, höchstens 100. |
| Online-Prüfung | HTTPS-GET von `www.apple.com/library/test/success.html` | Nur in einer Game-Center-Runde, nachdem die Verbindung zum letzten Gegner abgerissen ist (siehe Abschnitt 6.4). |
| Kartendateien | Uniform Type `de.wanner-it.creepsmash.map`, Endung `.creepmap` | Textformat, gelesen werden höchstens 64 KB. In einer Runde reist derselbe Text in `LobbyInfo` und `MatchSetup` mit. |
| Bestenlisten und Erfolge | GameKit | Schnellste Siege je Stärke und Gegnerzahl, 17 Erfolge. |

### Zuordnung fachlicher Partner zu Kanälen

| Fachlicher Partner | Technische Kanäle |
|---|---|
| Spieler | Touch, Tastatur und Zeiger am eigenen Gerät (kein Netzkanal) |
| Mitspieler | Online-Spiel (über Game Center) oder Spiel in der Nähe mit Suche in der Nähe |
| Game Center | Online-Spiel, Bestenlisten und Erfolge |
| CloudKit | Online-Anzeige |
| Dateien, AirDrop, Nachrichten, Mail | Kartendateien, Netzwerkprotokoll über den Teilen-Dialog |
| App Store, TestFlight, GitHub Pages | zur Laufzeit keine |
| www.apple.com | Online-Prüfung. Kein fachlicher Partner, nur ein technisches Hilfsmittel nach einem Verbindungsabbruch. |

### Risiken an den externen Schnittstellen

| Schnittstelle | Risiko | Wirkung und Umgang |
|---|---|---|
| Game Center | Nicht erreichbar, oder Apple ändert GameKit | Keine Online-Spiele. Spiele in der Nähe und gegen den Computer gehen weiter. Siehe R1 und R4 in Abschnitt 11. |
| CloudKit | CloudKit ist nicht erreichbar oder auf dem Gerät ist kein iCloud-Konto angemeldet. | Ohne Antwort erscheint keine Anzahl. Ohne iCloud-Konto wird das Gerät nicht mitgezählt. Das Spiel funktioniert trotzdem. |
| Bonjour, lokales Netz | Der Spieler verweigert die Erlaubnis für das lokale Netz. | Spiele in der Nähe finden sich nicht. Die App zeigt, wo sich das in den iOS-Einstellungen erlauben lässt. |
| www.apple.com | Apple entfernt oder ändert die Testseite. | Die Prüfung schlägt fehl. Nach einem Verbindungsabbruch gewinnt dann kein Gerät (ADR-8). Geprüft werden Status 200, Größe und Inhalt der Antwort. |
| Kartendateien | Eine empfangene Datei ist zu groß, kaputt oder feindlich. | Gelesen werden höchstens 64 KB. Die App bietet die Karte nur an, wenn sie alle Regeln erfüllt (Abschnitt 8.3). |
| Andere Geräte | Eine veränderte App sendet ungültige Befehle. | Jedes Gerät lehnt sie gleich ab (Q15 in Abschnitt 10). |
