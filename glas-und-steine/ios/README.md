# Glas & Steine – iPhone- & iPad-App

SwiftUI-App mit Liquid-Glass-Design (iOS 26). Auf iOS 18–25 wird automatisch auf Material-Effekte zurückgegriffen.

```
ios/
├── GlasUndSteine.swiftpm/      ← die App (Swift Playgrounds / Xcode)
│   ├── Package.swift           App-Einstellungen (Name, Icon, Geräte)
│   ├── Core/                   Logik ohne UI: Modelle, API-Client, App-Zustand
│   └── App/                    SwiftUI-Oberfläche
│       ├── Components/         Glas-Stil, Eintrags-Zeile
│       └── Views/              Login, Inbox, Steine, Detail, Glas, Einstellungen
├── Package.swift               nur für automatische Tests der Logik (läuft auch auf Linux)
└── Tests/GlasCoreTests/        Tests mit echten Backend-Antworten
```

## Bildschirme

| Tab | Inhalt |
|---|---|
| **Inbox** | Ideen-Eingang mit Eingabezeile unten (Enter = speichern). Wischen nach rechts sortiert in große Steine, kleine Steine oder Sand ein. |
| **Steine** | iPad: Spalten Inbox, große Steine, kleine Steine, Sand mit Drag & Drop. iPhone: Liste mit Abschnitten. Filter nach Thema und Teilnehmer. |
| **Glas** | Wochenansicht: das „Glas“ füllt sich mit eingeplanter Zeit pro Größe. Große Steine ohne Termin und Outlook-Termine der Woche. |
| **Einstellungen** | Haushalt, Einladungscode teilen, Themen und Kreise ergänzen, Outlook verbinden. |

Detailansicht eines Eintrags: Titel, Notizen, Größe, Status, Thema, Teilnehmer, verantwortliche Person, privat, Fälligkeit, Checkliste, Kommentare, **„In Outlook eintragen“** (optional mit Einladung an den Partner) und .ics-Export.

Auf dem iPad wird die Tab-Leiste automatisch zur Seitenleiste.

## Ohne Mac: so kommt die App aufs iPad

**Swift Playgrounds auf dem iPad** (kostenlos im App Store) kann SwiftUI-Apps direkt auf dem iPad bauen und starten:

1. Den Ordner `GlasUndSteine.swiftpm` aufs iPad bringen, z. B. über die **Dateien-App**: das Repository als ZIP von GitHub laden,
   entpacken und den Ordner `glas-und-steine/ios/GlasUndSteine.swiftpm` nach iCloud Drive → Playgrounds legen.
2. In Swift Playgrounds öffnen und auf ▶︎ tippen.
3. Unter **Server** im Login die Adresse des Backends eintragen (siehe unten) und anmelden.

Hinweise:
- Für **Liquid Glass** muss Swift Playgrounds das iOS-26-SDK mitbringen und das iPad iPadOS 26 haben. Mit älteren
  Versionen läuft die App trotzdem, dann mit klassischem Material-Look.
- Aus Swift Playgrounds kann man die App auch an **App Store Connect / TestFlight** schicken, damit sie auf dem
  iPhone läuft. Dafür braucht es einen Apple-Developer-Account (99 €/Jahr).
- Alternativ ohne eigenen Mac: Mac in der Cloud mieten oder den GitHub-Actions-Job „iOS-App bauen (macOS)“
  manuell starten (siehe unten).

## Backend-Adresse

Das iPad muss das Backend erreichen können:
- **Zum Ausprobieren:** Backend auf einem Windows-PC im selben WLAN starten (`npm run dev` in `backend/`) und im Login
  `http://<IP-des-PCs>:3000` eintragen. iOS erlaubt unverschlüsseltes HTTP für direkte IP-Adressen. Beim ersten
  Verbindungsversuch fragt iOS ggf. nach „Lokales Netzwerk“: erlauben.
- **Für den Alltag:** Backend mit HTTPS ins Internet stellen (z. B. ein kleiner Cloud-Server oder ein PaaS-Anbieter
  in der EU).

## Tests

Die Logik in `Core/` (API-Client, JSON, Synchronisation, optimistische Updates, Wochenberechnung) wird bei jedem Push
per GitHub Actions auf Linux getestet (Workflow „Glas & Steine“). Lokal mit installiertem Swift:

```bash
cd ios
swift test
```

Die Oberfläche (`App/`) braucht SwiftUI und lässt sich daher nur auf Apple-Geräten bauen: Swift Playgrounds auf dem
iPad, Xcode auf einem Mac oder den manuellen macOS-Job in GitHub Actions (Actions → „Glas & Steine“ →
„Run workflow“ → „iOS-App bauen“ anhaken; verbraucht macOS-Minuten).

## Nächste Schritte

- Sign in with Apple statt E-Mail-Login
- Wochenplanungs-Ritual als geführter Ablauf („Erst die großen Steine setzen“)
- Widget und Share-Sheet-Erweiterung für die Schnell-Erfassung (benötigen Xcode)
- Offline-Speicher (SwiftData) mit späterem Abgleich
