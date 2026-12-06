# Glas & Steine

Gemeinsame Planungs-App für Christoph & Eva: zuerst die großen Steine, dann die kleinen Steine, zuletzt der Sand.
Ziel und Anforderungen stehen in [`GOAL.md`](GOAL.md).

| Teil | Stand |
|---|---|
| `backend/` – REST-API (Node.js 22, TypeScript, Fastify, PostgreSQL) | Grundgerüst steht, getestet |
| `ios/` – iPhone/iPad-App (SwiftUI, Liquid Glass) | Gerüst steht; Logik getestet, Oberfläche ungetestet (braucht Apple-Gerät) |
| Web-App/PWA für Windows | offen |

## Backend starten

```bash
cd backend
docker compose up -d          # PostgreSQL 16 (oder eigene Instanz)
cp .env.example .env          # Werte anpassen
npm install
npm run dev                   # spielt Migrationen ein, startet auf :3000
```

Tests (brauchen eine leere Test-Datenbank; Standard: `postgres://glas:glas@localhost:5432/glas_test`,
überschreibbar mit `TEST_DATABASE_URL`):

```bash
npm test
```

## Datenmodell

- **households**: der gemeinsame Bereich; Beitritt über `invite_code`
- **items**: Idee/Aufgabe/Plan. `size` = `big_rock` | `pebble` | `sand`, `NULL` = Inbox.
  Status `idea` → `planned` → `in_progress` → `done`. Notizen, Checkliste, Links, Fälligkeit, Termin, privat-Flag.
- **topics**: Themen (Standard: Sport & Vereine, Urlaub & Reisen, Ausbildung, Haushalt, Finanzen, Gesundheit, Social Media)
- **circles**: Teilnehmer-Kreise (Standard: Ich, Paar, Familie, Freunde)
- **item_comments**, **calendar_links** (Eintrag ↔ Outlook-Termin), **microsoft_tokens** (AES-256-GCM-verschlüsselt)

## API (Kurzüberblick)

Alle Routen außer `/health`, `/auth/*` und dem OAuth-Callback brauchen `Authorization: Bearer <token>`.

| Methode | Pfad | Zweck |
|---|---|---|
| POST | `/auth/dev-login` | Lokale Anmeldung per E-Mail (nur mit `DEV_LOGIN=true`) |
| GET | `/me` | Eigenes Profil, ob Outlook verbunden ist |
| GET/POST | `/households` | Eigene Haushalte / neuen anlegen (inkl. Standard-Themen und -Kreise) |
| POST | `/households/join` | Mit Einladungscode beitreten |
| GET | `/households/:id` | Haushalt mit Mitgliedern, Themen, Kreisen |
| POST | `/households/:hid/topics`, `/households/:hid/circles` | Thema/Kreis anlegen |
| PATCH/DELETE | `/topics/:id`, `/circles/:id` | Thema/Kreis ändern/löschen |
| GET | `/households/:hid/items` | Liste; Filter `bucket=inbox\|big_rock\|pebble\|sand`, `status`, `topic_id`, `circle_id`; Delta-Sync mit `updated_since` |
| POST | `/households/:hid/items` | Idee erfassen (nur `title` ist Pflicht) |
| GET/PATCH/DELETE | `/items/:id` | Lesen / Teil-Update (Bucket wechseln = `size` patchen) / Soft-Delete |
| GET/POST | `/items/:id/comments` | Kommentare |
| GET | `/households/:hid/glass?from&to` | „Das Glas“: eingeplante Minuten pro Größe, offene Einträge ohne Termin, Hinweis |
| GET | `/calendar/microsoft/connect` | URL für die Outlook-Anmeldung (OAuth) |
| GET | `/calendar/microsoft/callback` | OAuth-Rückkehr von Microsoft |
| DELETE | `/calendar/microsoft` | Outlook trennen |
| GET | `/calendar/events?from&to` | Outlook-Termine eines Zeitraums |
| POST | `/items/:id/calendar-event` | Outlook-Termin aus Eintrag erzeugen bzw. aktualisieren (`start`, `end`, `invite_household`, `attendees`) |
| GET | `/items/:id/ics` | .ics-Export als Fallback |

## Outlook einrichten

1. In [Microsoft Entra](https://entra.microsoft.com) eine App registrieren
   (Kontotyp: „Persönliche Microsoft-Konten und Organisationskonten“ → `MS_TENANT=common`).
2. Redirect-URI (Web) = `MS_REDIRECT_URI`, z. B. `http://localhost:3000/calendar/microsoft/callback`.
3. Delegierte Berechtigungen: `Calendars.ReadWrite`, `User.Read`, `offline_access`.
4. Client-Secret anlegen und `MS_CLIENT_ID`, `MS_CLIENT_SECRET`, `TOKEN_ENCRYPTION_KEY` in `.env` setzen.

## Nächste Schritte

- Sign in with Apple / Microsoft statt `dev-login` (Identity-Token prüfen, dann gleiches User-Upsert)
- Echtzeit-Push (Server-Sent Events oder WebSocket) zusätzlich zum Delta-Sync
- Outlook → App: Änderungen an verknüpften Terminen zurückholen (Graph Delta Query / Webhooks)
- Anhänge/Fotos (Object Storage)
- SwiftUI-Client gegen diese API
