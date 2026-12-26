# 7 Verteilungssicht

## 7.1 Infrastruktur Ebene 1

CreepSmash hat keine eigene Infrastruktur. Alles läuft auf den Geräten der Spieler oder bei Apple und
GitHub.

```mermaid
flowchart TB
    subgraph dev["Mac des Entwicklers"]
        xcode[Xcode, build.sh]
        sim[iOS-Simulatoren<br/>2 bis 4 für Netzwerktests]
        tools[tools/: Karten, Sprites, Töne,<br/>Energieskripte, App-Store-Einrichtung]
    end
    subgraph apple["Apple"]
        asc[App Store Connect]
        tf[TestFlight]
        store[App Store]
        gc[Game Center]
        ck[CloudKit]
    end
    subgraph gh["GitHub"]
        repo[Repository CreepSmashIOS<br/>Code und Dokumentation]
        pages[Diavolezza.github.io<br/>Support- und Datenschutzseite]
    end
    subgraph devices["Geräte der Spieler"]
        iphone[iPhone, iOS ab 17]
        ipad[iPad, iPadOS ab 17]
        mac[Mac mit Apple Silicon<br/>iPad-App]
    end

    xcode -- "tools/appstore/release.sh<br/>archivieren und hochladen" --> asc
    asc --> tf
    asc --> store
    tf -- "Testversionen mit Netzwerkprotokoll" --> iphone
    store --> iphone
    store --> ipad
    store --> mac
    xcode -- "git push" --> repo
    iphone <--> gc
    ipad <--> gc
    mac <--> gc
    iphone <--> ck
    ipad <--> ck
    mac <--> ck
    iphone <-. "Bonjour, gleiches WLAN<br/>oder direkt" .-> ipad
```

| Element | Beschreibung |
|---|---|
| Mac des Entwicklers | Bauen, Testen und Veröffentlichen. `./build.sh` führt die Kern-Tests aus und startet Simulatoren. `tools/appstore/release.sh` archiviert die App und lädt sie in App Store Connect hoch. |
| App Store Connect | Metadaten der App auf Englisch und Deutsch, Bestenlisten und Erfolge in Game Center (eingerichtet mit `tools/appstore/game_center.py`), Prüfung und Veröffentlichung. |
| TestFlight | Testversionen für Freunde und Familie. Nur diese Versionen können das Netzwerkprotokoll (`NETLOG`) enthalten. |
| App Store | Die Release-Versionen für iPhone, iPad und Mac. |
| Game Center | Anmeldung, Spielersuche, Weiterleitung von Nachrichten zwischen Geräten, Bestenlisten und Erfolge. Apple betreibt es. |
| CloudKit | Öffentliche Datenbank für die Online-Anzeige. Apple betreibt sie. Das Schema wird einmal in der CloudKit Console eingerichtet ([Anleitung](../../appstore/cloudkit-presence.md)). |
| GitHub | Das öffentliche Repository mit Code und dieser Dokumentation. Supportseite und Datenschutzerklärung liegen im Repository `Diavolezza.github.io` (Ordner `creepsmash/`), die Quelldateien in `docs/appstore/web/`. |

### Zuordnung der Bausteine zu den Knoten

| Baustein oder Artefakt (Abschnitt 5) | Knoten |
|---|---|
| CreepSmash-App mit `CreepSmashCore`, `CreepSmashMapArt`, `MapPreview`, `MapThumbnail` | Geräte der Spieler, ausgeliefert über App Store oder TestFlight |
| Dieselbe App im Debug-Build | iOS-Simulatoren und Testgeräte am Mac des Entwicklers |
| Tests von `CreepSmashCore` (`swift test`) | Mac des Entwicklers |
| `tools/`, `build.sh` | Mac des Entwicklers. Ihre Ergebnisse (Assets, `BuiltInMaps.swift`) sind Teil der App. |
| Store-Texte, Bestenlisten, Erfolge | App Store Connect und Game Center. `tools/appstore/game_center.py` richtet Bestenlisten und Erfolge ein. |
| Supportseite und Datenschutzerklärung | GitHub Pages, Quelle in `docs/appstore/web/` |
| Diese Dokumentation, `docs/SPEC.md`, `docs/energy.md` | GitHub-Repository |

## 7.2 Infrastruktur Ebene 2: ein Gerät

| Software | Verpackung | Hinweise |
|---|---|---|
| CreepSmash-App | `CreepSmash.app`, Bundle-ID `de.wanner-it.creepsmash` | App-Target, `CreepSmashCore` und `CreepSmashMapArt` statisch gelinkt. |
| MapPreview | Quick-Look-Erweiterung | Liest höchstens 64 KB einer `.creepmap`-Datei. |
| MapThumbnail | Thumbnail-Erweiterung | Zeichnet das Kartenbild als Dateisymbol in der Dateien-App. |
| Daten in `UserDefaults` | App-Container | Rekorde, Einstellungen, Name, Sprache, schon an Game Center gesendete Werte. |
| Daten in Application Support | App-Container | Gespeichertes Spiel, eigene Karten und Karten von Freunden (`<id>.creepmap`). |
| Daten in Caches | App-Container | Bilder eigener Karten in 960 und 480 px. Das System darf sie löschen, die App zeichnet sie dann neu. |
| `Documents/netlog.txt` | App-Container, nur Testversionen | Netzwerkprotokoll, höchstens 4 MB. Tester schicken es mit „Protokoll senden“ in den Optionen. |

## 7.3 Build-Varianten

| Variante | Gebaut mit | Unterschiede |
|---|---|---|
| Debug | Xcode, `./build.sh` | `build.sh` setzt `SWIFT_OPTIMIZATION_LEVEL=-O`, damit gespeicherte Spiele schnell nachgespielt werden. |
| TestFlight | `release.sh`, wahlweise mit `NETLOG=1` | Mit `NETLOG=1` wird das Netzwerkprotokoll einkompiliert. Eine `NETLOG`-Version wird nie zur App-Store-Prüfung eingereicht. |
| App Store | `release.sh` | Kein Netzwerkprotokoll. |
