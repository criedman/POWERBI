# GOAL: „Glas & Steine“ – gemeinsame Planungs-App für Christoph & Eva

## Vision
Eine App, mit der wir zu zweit Ideen, Aufgaben und Pläne verwalten. Sie folgt der
Metapher vom Glas mit Steinen und Sand:
1. Zuerst die **großen Steine** einplanen (das Wichtigste: Urlaub, Familie, Ausbildung, Gesundheit)
2. dann die **kleinen Steine** (wichtig, aber flexibel)
3. zuletzt den **Sand** (Kleinkram, To-dos, Erledigungen)

Die App soll das sichtbar machen: Das „Glas“ einer Woche oder eines Monats füllt sich
erst mit großen Steinen. Wer Sand zuerst einfüllt, sieht, dass für die großen Steine
kein Platz mehr bleibt.

## Kernfunktionen (MVP)

### 1. Ideen-Eingang (Inbox)
- Eine Idee mit möglichst wenig Aufwand erfassen: ein Eingabefeld, optional Sprache
  (iOS-Diktat), Share-Sheet und Widget
- Neue Ideen landen zuerst unsortiert in der Inbox und werden später einsortiert

### 2. Buckets / Kategorisierung
Jede Idee wird einsortiert nach:
- **Größe:** Großer Stein / Kleiner Stein / Sand
- **Thema:** Sport & Vereine, Urlaub & Reisen, Ausbildung & Weiterbildung, Haushalt,
  Finanzen, Gesundheit, Social Media, frei erweiterbar
- **Teilnehmer / Kreis:** Ich, Eva, Paar, Familie, Freunde, frei erweiterbar
- Sortieren per Drag & Drop zwischen Buckets (auf dem iPad mit Split View)

### 3. Bearbeiten & Ausarbeiten
- Pro Eintrag: Titel, Notizen (Rich Text / Markdown), Checkliste, Links, Anhänge/Fotos,
  Fälligkeit, Status (Idee → Geplant → In Arbeit → Erledigt), Verantwortliche/r
- Kommentare bzw. Notizen zwischen Christoph und Eva

### 4. Outlook-Integration
- **Termin aus Idee erzeugen:** Aus einem Eintrag mit einem Klick einen Outlook-Termin
  anlegen. Titel, Notizen und Teilnehmer werden übernommen, zurück in der App bleibt
  ein Link zum Termin.
- **Kalender-Übertragung / Sync:** Outlook-Kalender lesen und in der Wochenansicht
  zeigen, damit man sieht, wo noch Platz für Steine ist. Termine, die in der App
  erstellt wurden, bleiben synchron (zwei Richtungen).
- Technik: Microsoft Graph API (OAuth 2.0, Scope `Calendars.ReadWrite`)
- Fallback: .ics-Export bzw. Einladung per Mail

### 5. Gemeinsame Nutzung
- Ein gemeinsamer Bereich („Haushalt“) für Christoph & Eva plus private Einträge
- Echtzeit-Sync zwischen allen Geräten, offline nutzbar mit späterer Synchronisation

### 6. Planungsansicht „Das Glas“
- Wochen- und Monatsansicht als visuelles Glas: große Steine, kleine Steine und Sand
  als gestapelte Flächen, zusammen mit den Outlook-Terminen
- Wochenplanungs-Ritual: geführter Ablauf „Erst die großen Steine setzen“

## Plattformen
- **iPhone & iPad (Priorität 1):** native App in SwiftUI, iOS/iPadOS 26+, mit
  **Liquid Glass**-Design (Apple Human Interface Guidelines, `glassEffect`, native
  Tab-Bar und Sidebar). iPad mit Sidebar, Split View, Tastatur-Shortcuts und
  Apple-Pencil-Notizen.
- **Windows Desktop (Priorität 2):** über eine Web-App/PWA (installierbar, gleiche
  Backend-API) oder alternativ eine native Windows-App. Die Optik lehnt sich an den
  Glass-Look an (Fluent Acrylic/Mica).
- Optional: macOS über SwiftUI Multiplatform

## Architektur
- **Frontend:** SwiftUI (iOS/iPadOS) + Web-Frontend (z. B. React/Next.js oder SvelteKit)
  für Windows/Browser
- **Backend:** sauber getrennte REST-API – umgesetzt mit Node.js/TypeScript (Fastify)
  und PostgreSQL (siehe `backend/`)
- **Auth:** Sign in with Apple + Microsoft-Konto (wird für Outlook ohnehin gebraucht)
- **Datenmodell (Kern):** User, Household, Item (Größe, Thema, Teilnehmer, Status,
  Notizen, Fälligkeit), Topic, Circle (Teilnehmer-Kreis), CalendarLink (Graph-Event-ID)
- **Sync:** Offline-first, Delta-Abfrage über `updated_since`, Soft-Delete,
  Konfliktauflösung nach „last write wins“ pro Feld
- **Datenschutz:** Hosting in der EU, DSGVO-konform, Daten nur für den eigenen Haushalt

## Nicht-Ziele (vorerst)
- Kein Team- oder Firmenprojektmanagement, keine Mehr-Haushalt-Mandanten
- Keine Integration von Google Kalender im MVP (später möglich)

## Akzeptanzkriterien
- [ ] Eine Idee ist auf dem iPhone in unter 5 Sekunden erfasst
- [ ] Ideen lassen sich per Drag & Drop in Größe, Thema und Teilnehmer-Buckets einsortieren
- [ ] Aus einem Eintrag entsteht mit einem Klick ein Outlook-Termin mit den Notizen
- [ ] Outlook-Termine erscheinen in der Glas-Wochenansicht
- [ ] Änderungen von Eva sind auf Christophs Geräten in unter 5 Sekunden sichtbar
- [ ] Die App läuft sauber auf iPhone, iPad (Hoch- und Querformat) und Windows (PWA)
- [ ] Das Design folgt Liquid Glass bzw. den Apple HIG und ist barrierefrei
      (Dynamic Type, VoiceOver)

## Vorgehen
1. Datenmodell + Backend-API + Auth  ← **Grundgerüst steht (`backend/`)**
2. iOS/iPadOS-App: Inbox, Buckets, Detailansicht  ← **Gerüst steht (`ios/`)**
3. Outlook-Anbindung über Graph (Termin erzeugen, dann lesen und synchronisieren)
4. Glas-Planungsansicht
5. Web-App/PWA für Windows
6. Feinschliff: Widgets, Share-Sheet, Siri-Shortcuts, Benachrichtigungen
