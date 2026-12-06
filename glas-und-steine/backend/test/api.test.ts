import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { randomBytes } from "node:crypto";
import type { FastifyInstance } from "fastify";
import { loadConfig } from "../src/config.js";
import { createPool, type Db } from "../src/db.js";
import { runMigrations } from "../src/migrate.js";
import { buildApp } from "../src/app.js";
import type { CalendarProvider, EventInput } from "../src/calendar/graph.js";

const DATABASE_URL = process.env.TEST_DATABASE_URL ?? "postgres://glas:glas@localhost:5432/glas_test";

// Outlook-Fake: merkt sich angelegte/aktualisierte Termine
const created: EventInput[] = [];
const updated: { id: string; ev: EventInput }[] = [];
const fakeOutlook: CalendarProvider = {
  authorizeUrl: (state) => `https://login.example/authorize?state=${state}`,
  exchangeCode: async () => ({ access_token: "acc", refresh_token: "ref", expires_in: 3600 }),
  refresh: async () => ({ access_token: "acc2", refresh_token: "ref2", expires_in: 3600 }),
  createEvent: async (_t, ev) => {
    created.push(ev);
    return { id: `evt-${created.length}`, web_link: "https://outlook.example/evt" };
  },
  updateEvent: async (_t, id, ev) => {
    updated.push({ id, ev });
  },
  listEvents: async () => [
    {
      id: "x",
      subject: "Zahnarzt",
      start: "2027-01-04T08:00:00.000Z",
      end: "2027-01-04T09:00:00.000Z",
      is_all_day: false,
      web_link: null,
    },
  ],
};

let app: FastifyInstance;
let db: Db;
let christoph: string;
let eva: string;
let householdId: string;
let topics: { id: string; name: string }[];
let circles: { id: string; name: string }[];

const auth = (token: string) => ({ authorization: `Bearer ${token}` });

async function login(email: string, display_name: string) {
  const res = await app.inject({ method: "POST", url: "/auth/dev-login", payload: { email, display_name } });
  expect(res.statusCode).toBe(200);
  return res.json().token as string;
}

beforeAll(async () => {
  db = createPool(DATABASE_URL);
  await db.query("DROP SCHEMA public CASCADE; CREATE SCHEMA public;");
  await runMigrations(db);
  const config = loadConfig({
    DATABASE_URL,
    JWT_SECRET: "test-secret-test-secret-test-secret-123",
    DEV_LOGIN: "true",
    TOKEN_ENCRYPTION_KEY: randomBytes(32).toString("base64"),
  });
  app = await buildApp({ config, db, calendarProvider: fakeOutlook });
  christoph = await login("christoph@example.com", "Christoph");
  eva = await login("eva@example.com", "Eva");
});

afterAll(async () => {
  await app?.close();
  await db?.end();
});

describe("Auth", () => {
  it("lehnt Anfragen ohne Token ab", async () => {
    const res = await app.inject({ method: "GET", url: "/households" });
    expect(res.statusCode).toBe(401);
  });

  it("liefert das eigene Profil", async () => {
    const res = await app.inject({ method: "GET", url: "/me", headers: auth(christoph) });
    expect(res.json()).toMatchObject({ display_name: "Christoph", outlook_connected: false });
  });
});

describe("Haushalt", () => {
  it("legt einen Haushalt mit Standard-Themen und -Kreisen an", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/households",
      headers: auth(christoph),
      payload: { name: "Christoph & Eva" },
    });
    expect(res.statusCode).toBe(201);
    householdId = res.json().id;
    const inviteCode = res.json().invite_code;

    // Eva ist noch kein Mitglied
    const denied = await app.inject({ method: "GET", url: `/households/${householdId}`, headers: auth(eva) });
    expect(denied.statusCode).toBe(403);

    const join = await app.inject({
      method: "POST",
      url: "/households/join",
      headers: auth(eva),
      payload: { invite_code: inviteCode },
    });
    expect(join.statusCode).toBe(200);

    const detail = await app.inject({ method: "GET", url: `/households/${householdId}`, headers: auth(eva) });
    const body = detail.json();
    expect(body.members.map((m: { display_name: string }) => m.display_name)).toEqual(["Christoph", "Eva"]);
    topics = body.topics;
    circles = body.circles;
    expect(topics.map((t) => t.name)).toContain("Urlaub & Reisen");
    expect(circles.map((c) => c.name)).toEqual(["Ich", "Paar", "Familie", "Freunde"]);
  });

  it("erlaubt eigene Themen, aber keine Duplikate", async () => {
    const payload = { name: "Garten", icon: "leaf", color: "#00AA00" };
    const ok = await app.inject({ method: "POST", url: `/households/${householdId}/topics`, headers: auth(eva), payload });
    expect(ok.statusCode).toBe(201);
    const dup = await app.inject({ method: "POST", url: `/households/${householdId}/topics`, headers: auth(eva), payload });
    expect(dup.statusCode).toBe(400);
  });
});

describe("Einträge", () => {
  let itemId: string;

  it("erfasst eine Idee in der Inbox und sortiert sie in einen Bucket", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/households/${householdId}/items`,
      headers: auth(christoph),
      payload: { title: "Sommerurlaub Kroatien planen" },
    });
    expect(res.statusCode).toBe(201);
    itemId = res.json().id;
    expect(res.json()).toMatchObject({ size: null, status: "idea" });

    const inbox = await app.inject({
      method: "GET",
      url: `/households/${householdId}/items?bucket=inbox`,
      headers: auth(eva),
    });
    expect(inbox.json().items.map((i: { id: string }) => i.id)).toContain(itemId);

    const urlaub = topics.find((t) => t.name === "Urlaub & Reisen")!;
    const paar = circles.find((c) => c.name === "Paar")!;
    const patch = await app.inject({
      method: "PATCH",
      url: `/items/${itemId}`,
      headers: auth(eva),
      payload: {
        size: "big_rock",
        topic_id: urlaub.id,
        circle_id: paar.id,
        notes: "Unterkunft auf Vis?",
        checklist: [{ text: "Fähre buchen", done: false }],
      },
    });
    expect(patch.statusCode).toBe(200);
    expect(patch.json()).toMatchObject({ size: "big_rock", title: "Sommerurlaub Kroatien planen" });

    const rocks = await app.inject({
      method: "GET",
      url: `/households/${householdId}/items?bucket=big_rock`,
      headers: auth(christoph),
    });
    expect(rocks.json().items).toHaveLength(1);
  });

  it("lehnt Themen aus fremden Haushalten und ungültige Werte ab", async () => {
    const other = await app.inject({
      method: "POST",
      url: "/households",
      headers: auth(eva),
      payload: { name: "Evas Verein" },
    });
    const otherTopics = (
      await app.inject({ method: "GET", url: `/households/${other.json().id}`, headers: auth(eva) })
    ).json().topics;
    const res = await app.inject({
      method: "PATCH",
      url: `/items/${itemId}`,
      headers: auth(eva),
      payload: { topic_id: otherTopics[0].id },
    });
    expect(res.statusCode).toBe(400);

    const bad = await app.inject({
      method: "PATCH",
      url: `/items/${itemId}`,
      headers: auth(eva),
      payload: { size: "boulder" },
    });
    expect(bad.statusCode).toBe(400);
  });

  it("zeigt private Einträge nur der Person, die sie angelegt hat", async () => {
    const res = await app.inject({
      method: "POST",
      url: `/households/${householdId}/items`,
      headers: auth(christoph),
      payload: { title: "Geschenk für Eva", is_private: true, size: "pebble" },
    });
    const id = res.json().id;
    expect((await app.inject({ method: "GET", url: `/items/${id}`, headers: auth(eva) })).statusCode).toBe(404);
    expect((await app.inject({ method: "GET", url: `/items/${id}`, headers: auth(christoph) })).statusCode).toBe(200);
  });

  it("liefert Änderungen und Löschungen per Delta-Sync", async () => {
    const before = new Date(Date.now() - 1).toISOString();
    const res = await app.inject({
      method: "POST",
      url: `/households/${householdId}/items`,
      headers: auth(eva),
      payload: { title: "Müll rausbringen", size: "sand" },
    });
    const id = res.json().id;
    expect((await app.inject({ method: "DELETE", url: `/items/${id}`, headers: auth(eva) })).statusCode).toBe(204);

    const normal = await app.inject({ method: "GET", url: `/households/${householdId}/items`, headers: auth(eva) });
    expect(normal.json().items.map((i: { id: string }) => i.id)).not.toContain(id);

    const delta = await app.inject({
      method: "GET",
      url: `/households/${householdId}/items?updated_since=${encodeURIComponent(before)}`,
      headers: auth(christoph),
    });
    const deleted = delta.json().items.find((i: { id: string }) => i.id === id);
    expect(deleted.deleted_at).not.toBeNull();
  });

  it("speichert Kommentare zwischen den Partnern", async () => {
    await app.inject({
      method: "POST",
      url: `/items/${itemId}/comments`,
      headers: auth(christoph),
      payload: { body: "Lieber Juli oder August?" },
    });
    const res = await app.inject({ method: "GET", url: `/items/${itemId}/comments`, headers: auth(eva) });
    expect(res.json()[0]).toMatchObject({ author_name: "Christoph", body: "Lieber Juli oder August?" });
  });

  describe("Outlook & Kalender", () => {
    it("verbindet Outlook über OAuth", async () => {
      const connect = await app.inject({ method: "GET", url: "/calendar/microsoft/connect", headers: auth(christoph) });
      const state = new URL(connect.json().authorize_url).searchParams.get("state")!;

      // Ein normaler Login-Token darf nicht als state missbraucht werden
      const forged = await app.inject({
        method: "GET",
        url: `/calendar/microsoft/callback?code=abc&state=${christoph}`,
      });
      expect(forged.statusCode).toBe(400);

      const cb = await app.inject({ method: "GET", url: `/calendar/microsoft/callback?code=abc&state=${state}` });
      expect(cb.statusCode).toBe(200);
      const me = await app.inject({ method: "GET", url: "/me", headers: auth(christoph) });
      expect(me.json().outlook_connected).toBe(true);

      // state darf nicht als Login-Token funktionieren
      const misuse = await app.inject({ method: "GET", url: "/me", headers: auth(state) });
      expect(misuse.statusCode).toBe(401);
    });

    it("erzeugt aus einer Idee einen Outlook-Termin und lädt Eva ein", async () => {
      const res = await app.inject({
        method: "POST",
        url: `/items/${itemId}/calendar-event`,
        headers: auth(christoph),
        payload: { start: "2027-01-05T18:00:00+01:00", end: "2027-01-05T19:30:00+01:00", invite_household: true },
      });
      expect(res.statusCode).toBe(201);
      expect(res.json().item).toMatchObject({ status: "planned" });
      expect(res.json().event).toMatchObject({ id: "evt-1", created: true });

      const ev = created.at(-1)!;
      expect(ev.subject).toBe("Sommerurlaub Kroatien planen");
      expect(ev.body).toContain("Großer Stein · Thema: Urlaub & Reisen · Mit: Paar");
      expect(ev.body).toContain("Unterkunft auf Vis?");
      expect(ev.body).toContain("☐ Fähre buchen");
      expect(ev.attendees).toEqual([{ email: "eva@example.com", name: "Eva" }]);
      expect(ev.start.toISOString()).toBe("2027-01-05T17:00:00.000Z");

      // Erneuter Aufruf aktualisiert den bestehenden Termin statt einen neuen anzulegen
      const again = await app.inject({
        method: "POST",
        url: `/items/${itemId}/calendar-event`,
        headers: auth(christoph),
        payload: {},
      });
      expect(again.statusCode).toBe(200);
      expect(updated.at(-1)!.id).toBe("evt-1");
      expect(created).toHaveLength(1);
    });

    it("liest Outlook-Termine eines Zeitraums", async () => {
      const res = await app.inject({
        method: "GET",
        url: "/calendar/events?from=2027-01-04T00:00:00Z&to=2027-01-11T00:00:00Z",
        headers: auth(christoph),
      });
      expect(res.json()[0].subject).toBe("Zahnarzt");
    });

    it("meldet, wenn Outlook nicht verbunden ist", async () => {
      const res = await app.inject({
        method: "POST",
        url: `/items/${itemId}/calendar-event`,
        headers: auth(eva),
        payload: {},
      });
      expect(res.statusCode).toBe(409);
    });

    it("exportiert eine .ics-Datei als Fallback", async () => {
      const res = await app.inject({ method: "GET", url: `/items/${itemId}/ics`, headers: auth(eva) });
      expect(res.statusCode).toBe(200);
      expect(res.headers["content-type"]).toContain("text/calendar");
      expect(res.body).toContain("SUMMARY:Sommerurlaub Kroatien planen");
      expect(res.body).toContain("DTSTART:20270105T170000Z");
    });
  });

  it("zeigt im Glas, wie voll die Woche ist", async () => {
    await app.inject({
      method: "POST",
      url: `/households/${householdId}/items`,
      headers: auth(eva),
      payload: {
        title: "Wocheneinkauf",
        size: "sand",
        scheduled_start: "2027-01-06T10:00:00Z",
        scheduled_end: "2027-01-06T11:00:00Z",
      },
    });
    await app.inject({
      method: "POST",
      url: `/households/${householdId}/items`,
      headers: auth(eva),
      payload: { title: "Halbmarathon-Training starten", size: "big_rock" },
    });
    const res = await app.inject({
      method: "GET",
      url: `/households/${householdId}/glass?from=2027-01-04T00:00:00Z&to=2027-01-11T00:00:00Z`,
      headers: auth(eva),
    });
    const glass = res.json();
    const layer = (s: string) => glass.layers.find((l: { size: string }) => l.size === s);
    expect(layer("big_rock")).toMatchObject({ scheduled_count: 1, scheduled_minutes: 90, unscheduled_open: 1 });
    expect(layer("sand")).toMatchObject({ scheduled_count: 1, scheduled_minutes: 60 });
    expect(glass.total_minutes).toBe(7 * 24 * 60);
    expect(glass.hint).toContain("große Steine");
  });
});
