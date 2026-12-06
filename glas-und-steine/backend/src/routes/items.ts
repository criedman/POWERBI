import type { FastifyInstance } from "fastify";
import { z } from "zod";
import type { Db } from "../db.js";
import { userId } from "../auth.js";
import { loadItemForUser, requireMember } from "../access.js";
import { badRequest } from "../errors.js";

export const SIZES = ["big_rock", "pebble", "sand"] as const;
export const STATUSES = ["idea", "planned", "in_progress", "done"] as const;

const checklistEntry = z.object({ text: z.string().min(1).max(200), done: z.boolean().default(false) });
const linkEntry = z.object({ title: z.string().max(200).default(""), url: z.url() });

const itemFields = z.object({
  title: z.string().trim().min(1).max(200),
  notes: z.string().max(20000).optional(),
  size: z.enum(SIZES).nullable().optional(),
  status: z.enum(STATUSES).optional(),
  topic_id: z.uuid().nullable().optional(),
  circle_id: z.uuid().nullable().optional(),
  assignee_id: z.uuid().nullable().optional(),
  is_private: z.boolean().optional(),
  due_date: z.iso.date().nullable().optional(),
  scheduled_start: z.iso.datetime({ offset: true }).nullable().optional(),
  scheduled_end: z.iso.datetime({ offset: true }).nullable().optional(),
  checklist: z.array(checklistEntry).max(100).optional(),
  links: z.array(linkEntry).max(50).optional(),
  sort_order: z.number().optional(),
});

const EDITABLE = Object.keys(itemFields.shape) as (keyof typeof itemFields.shape)[];
const JSON_COLUMNS = new Set(["checklist", "links"]);

const listQuery = z.object({
  bucket: z.enum(["inbox", ...SIZES]).optional(),
  status: z.enum(STATUSES).optional(),
  topic_id: z.uuid().optional(),
  circle_id: z.uuid().optional(),
  // Delta-Sync: nur Änderungen seit Zeitpunkt, inkl. gelöschter Einträge (deleted_at gesetzt)
  updated_since: z.iso.datetime({ offset: true }).optional(),
});

/** Stellt sicher, dass Thema/Kreis/Verantwortliche/r zum selben Haushalt gehören. */
async function validateRefs(db: Db, householdId: string, data: Record<string, unknown>) {
  const checks: [string, string, string][] = [
    ["topic_id", "SELECT 1 FROM topics WHERE id = $1 AND household_id = $2", "Thema"],
    ["circle_id", "SELECT 1 FROM circles WHERE id = $1 AND household_id = $2", "Kreis"],
    ["assignee_id", "SELECT 1 FROM household_members WHERE user_id = $1 AND household_id = $2", "Verantwortliche/r"],
  ];
  for (const [field, sql, label] of checks) {
    const value = data[field];
    if (value == null) continue;
    const { rowCount } = await db.query(sql, [value, householdId]);
    if (!rowCount) throw badRequest(`${label} gehört nicht zu diesem Haushalt`);
  }
}

function toParams(data: Record<string, unknown>) {
  const entries = EDITABLE.filter((k) => data[k] !== undefined).map(
    (k) => [k, JSON_COLUMNS.has(k) ? JSON.stringify(data[k]) : data[k]] as const,
  );
  return entries;
}

export async function itemRoutes(app: FastifyInstance, { db }: { db: Db }) {
  app.addHook("onRequest", app.authenticate);

  app.get("/households/:hid/items", async (req) => {
    const { hid } = z.object({ hid: z.uuid() }).parse(req.params);
    const uid = userId(req);
    await requireMember(db, hid, uid);
    const q = listQuery.parse(req.query);

    const where = ["household_id = $1", "(NOT is_private OR created_by = $2)"];
    const params: unknown[] = [hid, uid];
    const add = (clause: string, value: unknown) => {
      params.push(value);
      where.push(clause.replace("?", `$${params.length}`));
    };
    if (q.updated_since) add("updated_at > ?", q.updated_since);
    else where.push("deleted_at IS NULL");
    if (q.bucket === "inbox") where.push("size IS NULL");
    else if (q.bucket) add("size = ?", q.bucket);
    if (q.status) add("status = ?", q.status);
    if (q.topic_id) add("topic_id = ?", q.topic_id);
    if (q.circle_id) add("circle_id = ?", q.circle_id);

    const { rows } = await db.query(
      `SELECT * FROM items WHERE ${where.join(" AND ")} ORDER BY sort_order, created_at`,
      params,
    );
    return { items: rows, server_time: new Date().toISOString() };
  });

  app.post("/households/:hid/items", async (req, reply) => {
    const { hid } = z.object({ hid: z.uuid() }).parse(req.params);
    const uid = userId(req);
    await requireMember(db, hid, uid);
    const data = itemFields.parse(req.body);
    await validateRefs(db, hid, data);
    const fields = toParams(data);
    const cols = ["household_id", "created_by", ...fields.map(([k]) => k)];
    const vals = [hid, uid, ...fields.map(([, v]) => v)];
    const { rows } = await db.query(
      `INSERT INTO items (${cols.join(", ")}) VALUES (${cols.map((_, i) => `$${i + 1}`).join(", ")}) RETURNING *`,
      vals,
    );
    return reply.code(201).send(rows[0]);
  });

  app.get("/items/:id", async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const item = await loadItemForUser(db, id, userId(req));
    const links = await db.query(
      "SELECT provider, external_event_id, web_link, synced_at FROM calendar_links WHERE item_id = $1",
      [id],
    );
    return { ...item, calendar_links: links.rows };
  });

  // Teil-Update: nur mitgeschickte Felder werden geändert (last write wins pro Feld)
  app.patch("/items/:id", async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const uid = userId(req);
    const item = await loadItemForUser(db, id, uid);
    const data = itemFields.partial().parse(req.body);
    if (data.is_private !== undefined && item.created_by !== uid) {
      throw badRequest("Nur die Person, die den Eintrag angelegt hat, kann ihn privat/öffentlich schalten");
    }
    await validateRefs(db, item.household_id, data);
    const fields = toParams(data);
    if (!fields.length) return item;
    const set = fields.map(([k], i) => `${k} = $${i + 2}`).join(", ");
    const { rows } = await db
      .query(`UPDATE items SET ${set}, updated_at = now() WHERE id = $1 RETURNING *`, [
        id,
        ...fields.map(([, v]) => v),
      ])
      .catch((err) => {
        if (err.code === "23514") throw badRequest("Ende muss nach dem Beginn liegen");
        throw err;
      });
    return rows[0];
  });

  // Soft-Delete, damit andere Geräte die Löschung per Delta-Sync mitbekommen
  app.delete("/items/:id", async (req, reply) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    await loadItemForUser(db, id, userId(req));
    await db.query("UPDATE items SET deleted_at = now(), updated_at = now() WHERE id = $1", [id]);
    return reply.code(204).send();
  });

  app.get("/items/:id/comments", async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    await loadItemForUser(db, id, userId(req));
    const { rows } = await db.query(
      `SELECT c.id, c.body, c.created_at, c.author_id, u.display_name AS author_name
         FROM item_comments c JOIN users u ON u.id = c.author_id
        WHERE c.item_id = $1 ORDER BY c.created_at`,
      [id],
    );
    return rows;
  });

  app.post("/items/:id/comments", async (req, reply) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const uid = userId(req);
    await loadItemForUser(db, id, uid);
    const { body } = z.object({ body: z.string().trim().min(1).max(5000) }).parse(req.body);
    const { rows } = await db.query(
      "INSERT INTO item_comments (item_id, author_id, body) VALUES ($1, $2, $3) RETURNING *",
      [id, uid, body],
    );
    await db.query("UPDATE items SET updated_at = now() WHERE id = $1", [id]);
    return reply.code(201).send(rows[0]);
  });
}
