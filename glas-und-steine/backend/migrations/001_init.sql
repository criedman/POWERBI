-- Glas & Steine – Grundschema

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TYPE item_size   AS ENUM ('big_rock', 'pebble', 'sand');
CREATE TYPE item_status AS ENUM ('idea', 'planned', 'in_progress', 'done');

CREATE TABLE users (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  email         text NOT NULL UNIQUE,
  display_name  text NOT NULL,
  apple_sub     text UNIQUE,
  microsoft_oid text UNIQUE,
  created_at    timestamptz NOT NULL DEFAULT now()
);

-- Ein Haushalt = der gemeinsame Bereich (z. B. Christoph & Eva)
CREATE TABLE households (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name        text NOT NULL,
  invite_code text NOT NULL UNIQUE DEFAULT encode(gen_random_bytes(6), 'hex'),
  created_at  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE household_members (
  household_id uuid NOT NULL REFERENCES households(id) ON DELETE CASCADE,
  user_id      uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  role         text NOT NULL DEFAULT 'member' CHECK (role IN ('owner', 'member')),
  joined_at    timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (household_id, user_id)
);

-- Themen: Sport & Vereine, Urlaub, Ausbildung …
CREATE TABLE topics (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  household_id uuid NOT NULL REFERENCES households(id) ON DELETE CASCADE,
  name         text NOT NULL,
  color        text,
  icon         text,           -- SF-Symbol-Name, z. B. "figure.run"
  sort_order   int  NOT NULL DEFAULT 0,
  UNIQUE (household_id, name)
);

-- Teilnehmer-Kreise: Ich, Paar, Familie, Freunde …
CREATE TABLE circles (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  household_id uuid NOT NULL REFERENCES households(id) ON DELETE CASCADE,
  name         text NOT NULL,
  icon         text,
  sort_order   int  NOT NULL DEFAULT 0,
  UNIQUE (household_id, name)
);

-- Ein Eintrag (Idee / Aufgabe / Plan). size = NULL bedeutet: liegt noch in der Inbox.
CREATE TABLE items (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  household_id    uuid NOT NULL REFERENCES households(id) ON DELETE CASCADE,
  created_by      uuid NOT NULL REFERENCES users(id),
  assignee_id     uuid REFERENCES users(id) ON DELETE SET NULL,
  title           text NOT NULL,
  notes           text NOT NULL DEFAULT '',
  size            item_size,
  status          item_status NOT NULL DEFAULT 'idea',
  topic_id        uuid REFERENCES topics(id) ON DELETE SET NULL,
  circle_id       uuid REFERENCES circles(id) ON DELETE SET NULL,
  is_private      boolean NOT NULL DEFAULT false,
  due_date        date,
  scheduled_start timestamptz,
  scheduled_end   timestamptz,
  checklist       jsonb NOT NULL DEFAULT '[]'::jsonb,  -- [{ "text": "...", "done": false }]
  links           jsonb NOT NULL DEFAULT '[]'::jsonb,  -- [{ "title": "...", "url": "..." }]
  sort_order      double precision NOT NULL DEFAULT 0,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now(),
  deleted_at      timestamptz,
  CHECK (scheduled_end IS NULL OR scheduled_start IS NULL OR scheduled_end >= scheduled_start)
);

CREATE INDEX items_household_updated_idx ON items (household_id, updated_at);
CREATE INDEX items_household_schedule_idx ON items (household_id, scheduled_start);

-- Kommentare zwischen den Partnern
CREATE TABLE item_comments (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  item_id    uuid NOT NULL REFERENCES items(id) ON DELETE CASCADE,
  author_id  uuid NOT NULL REFERENCES users(id),
  body       text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- Verknüpfung Eintrag ↔ Outlook-Termin
CREATE TABLE calendar_links (
  item_id           uuid NOT NULL REFERENCES items(id) ON DELETE CASCADE,
  user_id           uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  provider          text NOT NULL DEFAULT 'outlook',
  external_event_id text NOT NULL,
  web_link          text,
  synced_at         timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (item_id, provider, user_id)
);

-- Microsoft-OAuth-Tokens (verschlüsselt gespeichert)
CREATE TABLE microsoft_tokens (
  user_id           uuid PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  access_token_enc  text NOT NULL,
  refresh_token_enc text NOT NULL,
  expires_at        timestamptz NOT NULL,
  updated_at        timestamptz NOT NULL DEFAULT now()
);
