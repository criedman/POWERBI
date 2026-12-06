import type { FastifyInstance } from "fastify";
import { z } from "zod";
import type { Db } from "../db.js";
import type { Cipher } from "../crypto.js";
import type { CalendarProvider } from "../calendar/graph.js";
import { buildIcs } from "../calendar/ics.js";
import { userId } from "../auth.js";
import { loadItemForUser } from "../access.js";
import { HttpError, badRequest } from "../errors.js";

interface Options {
  db: Db;
  provider: CalendarProvider | null; // null = Outlook nicht konfiguriert
  cipher: Cipher | null;
}

const SIZE_LABEL: Record<string, string> = { big_rock: "Großer Stein", pebble: "Kleiner Stein", sand: "Sand" };

export async function calendarRoutes(app: FastifyInstance, { db, provider, cipher }: Options) {
  function requireOutlook() {
    if (!provider || !cipher) throw new HttpError(501, "Outlook-Anbindung ist auf dem Server nicht konfiguriert");
    return { provider, cipher };
  }

  async function storeTokens(uid: string, tokens: { access_token: string; refresh_token: string; expires_in: number }) {
    const { cipher } = requireOutlook();
    await db.query(
      `INSERT INTO microsoft_tokens (user_id, access_token_enc, refresh_token_enc, expires_at)
       VALUES ($1, $2, $3, now() + make_interval(secs => $4))
       ON CONFLICT (user_id) DO UPDATE SET access_token_enc = EXCLUDED.access_token_enc,
         refresh_token_enc = EXCLUDED.refresh_token_enc, expires_at = EXCLUDED.expires_at, updated_at = now()`,
      [uid, cipher.encrypt(tokens.access_token), cipher.encrypt(tokens.refresh_token), tokens.expires_in],
    );
  }

  /** Gültigen Access-Token holen, bei Bedarf über den Refresh-Token erneuern. */
  async function accessToken(uid: string): Promise<string> {
    const { provider, cipher } = requireOutlook();
    const { rows } = await db.query("SELECT * FROM microsoft_tokens WHERE user_id = $1", [uid]);
    if (!rows[0]) throw new HttpError(409, "Outlook ist noch nicht verbunden");
    if (new Date(rows[0].expires_at).getTime() - Date.now() > 60_000) {
      return cipher.decrypt(rows[0].access_token_enc);
    }
    const fresh = await provider.refresh(cipher.decrypt(rows[0].refresh_token_enc));
    await storeTokens(uid, fresh);
    return fresh.access_token;
  }

  // 1) Client ruft das auf und öffnet die zurückgegebene URL (ASWebAuthenticationSession / Browser)
  app.get("/calendar/microsoft/connect", { onRequest: [app.authenticate] }, async (req) => {
    const { provider } = requireOutlook();
    const state = app.jwt.sign({ sub: userId(req), purpose: "ms-oauth" }, { expiresIn: "10m" });
    return { authorize_url: provider.authorizeUrl(state) };
  });

  // 2) Microsoft leitet hierher zurück
  app.get("/calendar/microsoft/callback", async (req, reply) => {
    const { provider } = requireOutlook();
    const q = z.object({ code: z.string().optional(), state: z.string(), error: z.string().optional() }).parse(req.query);
    let payload: { sub: string; purpose?: string };
    try {
      payload = app.jwt.verify(q.state);
    } catch {
      throw badRequest("Ungültiger oder abgelaufener state");
    }
    if (payload.purpose !== "ms-oauth") throw badRequest("Ungültiger state");
    if (q.error || !q.code) throw badRequest(`Outlook-Verbindung abgebrochen: ${q.error ?? "kein Code"}`);
    await storeTokens(payload.sub, await provider.exchangeCode(q.code));
    return reply.type("text/html").send("<p>Outlook ist verbunden. Du kannst dieses Fenster schließen.</p>");
  });

  app.delete("/calendar/microsoft", { onRequest: [app.authenticate] }, async (req, reply) => {
    await db.query("DELETE FROM microsoft_tokens WHERE user_id = $1", [userId(req)]);
    return reply.code(204).send();
  });

  // Outlook-Termine eines Zeitraums (für die Glas-/Wochenansicht)
  app.get("/calendar/events", { onRequest: [app.authenticate] }, async (req) => {
    const { provider } = requireOutlook();
    const { from, to } = z
      .object({ from: z.iso.datetime({ offset: true }), to: z.iso.datetime({ offset: true }) })
      .parse(req.query);
    const token = await accessToken(userId(req));
    return provider.listEvents(token, new Date(from), new Date(to));
  });

  const eventBody = z.object({
    start: z.iso.datetime({ offset: true }).optional(),
    end: z.iso.datetime({ offset: true }).optional(),
    invite_household: z.boolean().default(false), // Partner/in als Teilnehmer einladen
    attendees: z.array(z.object({ email: z.email(), name: z.string().optional() })).default([]),
  });

  function resolveTimes(item: Record<string, any>, body: z.infer<typeof eventBody>) {
    const start = body.start ? new Date(body.start) : item.scheduled_start ? new Date(item.scheduled_start) : null;
    if (!start) throw badRequest("Kein Termin: 'start' mitschicken oder scheduled_start am Eintrag setzen");
    const end = body.end
      ? new Date(body.end)
      : item.scheduled_end && !body.start
        ? new Date(item.scheduled_end)
        : new Date(start.getTime() + 60 * 60 * 1000);
    if (end <= start) throw badRequest("Ende muss nach dem Beginn liegen");
    return { start, end };
  }

  async function describe(item: Record<string, any>) {
    const { rows } = await db.query(
      `SELECT t.name AS topic, c.name AS circle FROM items i
         LEFT JOIN topics t ON t.id = i.topic_id LEFT JOIN circles c ON c.id = i.circle_id WHERE i.id = $1`,
      [item.id],
    );
    const meta = [
      item.size && SIZE_LABEL[item.size],
      rows[0]?.topic && `Thema: ${rows[0].topic}`,
      rows[0]?.circle && `Mit: ${rows[0].circle}`,
    ].filter(Boolean);
    const checklist = (item.checklist as { text: string; done: boolean }[])
      .map((c) => `${c.done ? "☑" : "☐"} ${c.text}`)
      .join("\n");
    return [meta.join(" · "), item.notes, checklist].filter(Boolean).join("\n\n");
  }

  // Termin aus einer Idee erzeugen (oder bestehenden Termin aktualisieren)
  app.post("/items/:id/calendar-event", { onRequest: [app.authenticate] }, async (req, reply) => {
    const { provider } = requireOutlook();
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const uid = userId(req);
    const item = await loadItemForUser(db, id, uid);
    const body = eventBody.parse(req.body ?? {});
    const { start, end } = resolveTimes(item, body);

    const attendees = [...body.attendees];
    if (body.invite_household) {
      const { rows } = await db.query(
        `SELECT u.email, u.display_name FROM household_members m JOIN users u ON u.id = m.user_id
          WHERE m.household_id = $1 AND m.user_id <> $2`,
        [item.household_id, uid],
      );
      attendees.push(...rows.map((r) => ({ email: r.email, name: r.display_name })));
    }

    const token = await accessToken(uid);
    const input = { subject: item.title, body: await describe(item), start, end, attendees };
    const existing = await db.query(
      "SELECT external_event_id, web_link FROM calendar_links WHERE item_id = $1 AND provider = 'outlook' AND user_id = $2",
      [id, uid],
    );

    let link: { id: string; web_link: string | null };
    if (existing.rows[0]) {
      await provider.updateEvent(token, existing.rows[0].external_event_id, input);
      link = { id: existing.rows[0].external_event_id, web_link: existing.rows[0].web_link };
      await db.query(
        "UPDATE calendar_links SET synced_at = now() WHERE item_id = $1 AND provider = 'outlook' AND user_id = $2",
        [id, uid],
      );
    } else {
      link = await provider.createEvent(token, input);
      await db.query(
        "INSERT INTO calendar_links (item_id, user_id, external_event_id, web_link) VALUES ($1, $2, $3, $4)",
        [id, uid, link.id, link.web_link],
      );
    }

    const { rows } = await db.query(
      `UPDATE items SET scheduled_start = $2, scheduled_end = $3,
              status = CASE WHEN status = 'idea' THEN 'planned'::item_status ELSE status END,
              updated_at = now()
        WHERE id = $1 RETURNING *`,
      [id, start, end],
    );
    return reply.code(existing.rows[0] ? 200 : 201).send({
      item: rows[0],
      event: { id: link.id, web_link: link.web_link, created: !existing.rows[0] },
    });
  });

  // Fallback ohne Outlook-Konto: .ics-Datei zum Importieren
  app.get("/items/:id/ics", { onRequest: [app.authenticate] }, async (req, reply) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const item = await loadItemForUser(db, id, userId(req));
    const q = z
      .object({ start: z.iso.datetime({ offset: true }).optional(), end: z.iso.datetime({ offset: true }).optional() })
      .parse(req.query);
    const { start, end } = resolveTimes(item, { ...q, invite_household: false, attendees: [] });
    const ics = buildIcs({ uid: item.id, title: item.title, description: await describe(item), start, end });
    return reply
      .type("text/calendar; charset=utf-8")
      .header("Content-Disposition", `attachment; filename="termin-${item.id}.ics"`)
      .send(ics);
  });
}
