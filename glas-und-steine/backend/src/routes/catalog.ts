import type { FastifyInstance } from "fastify";
import { z } from "zod";
import type { Db } from "../db.js";
import { userId } from "../auth.js";
import { requireMember } from "../access.js";
import { badRequest, notFound } from "../errors.js";

/** CRUD für Themen (topics) und Teilnehmer-Kreise (circles). */
const kinds = {
  topics: { table: "topics", label: "Thema", columns: ["name", "icon", "color", "sort_order"] },
  circles: { table: "circles", label: "Kreis", columns: ["name", "icon", "sort_order"] },
} as const;

const entrySchema = z.object({
  name: z.string().min(1).max(60),
  icon: z.string().max(80).nullable().optional(),
  color: z
    .string()
    .regex(/^#[0-9A-Fa-f]{6}$/)
    .nullable()
    .optional(),
  sort_order: z.number().int().optional(),
});

export async function catalogRoutes(app: FastifyInstance, { db }: { db: Db }) {
  app.addHook("onRequest", app.authenticate);

  for (const [path, kind] of Object.entries(kinds)) {
    const pick = (data: Record<string, unknown>) =>
      Object.entries(data).filter(([k, v]) => v !== undefined && (kind.columns as readonly string[]).includes(k));

    app.post(`/households/:hid/${path}`, async (req, reply) => {
      const { hid } = z.object({ hid: z.uuid() }).parse(req.params);
      await requireMember(db, hid, userId(req));
      const fields = pick(entrySchema.parse(req.body));
      const cols = ["household_id", ...fields.map(([k]) => k)];
      const vals = [hid, ...fields.map(([, v]) => v)];
      const { rows } = await db
        .query(
          `INSERT INTO ${kind.table} (${cols.join(", ")}) VALUES (${cols.map((_, i) => `$${i + 1}`).join(", ")}) RETURNING *`,
          vals,
        )
        .catch((err) => {
          if (err.code === "23505") throw badRequest(`${kind.label} existiert bereits`);
          throw err;
        });
      return reply.code(201).send(rows[0]);
    });

    app.patch(`/${path}/:id`, async (req) => {
      const { id } = z.object({ id: z.uuid() }).parse(req.params);
      const fields = pick(entrySchema.partial().parse(req.body));
      const existing = await db.query(`SELECT household_id FROM ${kind.table} WHERE id = $1`, [id]);
      if (!existing.rows[0]) throw notFound(kind.label);
      await requireMember(db, existing.rows[0].household_id, userId(req));
      if (!fields.length) return (await db.query(`SELECT * FROM ${kind.table} WHERE id = $1`, [id])).rows[0];
      const set = fields.map(([k], i) => `${k} = $${i + 2}`).join(", ");
      const { rows } = await db.query(`UPDATE ${kind.table} SET ${set} WHERE id = $1 RETURNING *`, [
        id,
        ...fields.map(([, v]) => v),
      ]);
      return rows[0];
    });

    app.delete(`/${path}/:id`, async (req, reply) => {
      const { id } = z.object({ id: z.uuid() }).parse(req.params);
      const existing = await db.query(`SELECT household_id FROM ${kind.table} WHERE id = $1`, [id]);
      if (!existing.rows[0]) throw notFound(kind.label);
      await requireMember(db, existing.rows[0].household_id, userId(req));
      await db.query(`DELETE FROM ${kind.table} WHERE id = $1`, [id]);
      return reply.code(204).send();
    });
  }
}
