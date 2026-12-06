import type { FastifyInstance } from "fastify";
import { z } from "zod";
import type { Db } from "../db.js";
import { userId } from "../auth.js";
import { requireMember } from "../access.js";
import { DEFAULT_CIRCLES, DEFAULT_TOPICS } from "../defaults.js";
import { notFound } from "../errors.js";

const idParam = z.object({ id: z.uuid() });

export async function householdRoutes(app: FastifyInstance, { db }: { db: Db }) {
  app.addHook("onRequest", app.authenticate);

  app.get("/households", async (req) => {
    const { rows } = await db.query(
      `SELECT h.id, h.name, m.role FROM households h
         JOIN household_members m ON m.household_id = h.id
        WHERE m.user_id = $1 ORDER BY h.created_at`,
      [userId(req)],
    );
    return rows;
  });

  app.post("/households", async (req, reply) => {
    const { name } = z.object({ name: z.string().min(1).max(80) }).parse(req.body);
    const client = await db.connect();
    try {
      await client.query("BEGIN");
      const { rows } = await client.query(
        "INSERT INTO households (name) VALUES ($1) RETURNING id, name, invite_code",
        [name],
      );
      const h = rows[0];
      await client.query("INSERT INTO household_members (household_id, user_id, role) VALUES ($1, $2, 'owner')", [
        h.id,
        userId(req),
      ]);
      for (const [i, t] of DEFAULT_TOPICS.entries()) {
        await client.query(
          "INSERT INTO topics (household_id, name, icon, color, sort_order) VALUES ($1, $2, $3, $4, $5)",
          [h.id, t.name, t.icon, t.color, i],
        );
      }
      for (const [i, c] of DEFAULT_CIRCLES.entries()) {
        await client.query("INSERT INTO circles (household_id, name, icon, sort_order) VALUES ($1, $2, $3, $4)", [
          h.id,
          c.name,
          c.icon,
          i,
        ]);
      }
      await client.query("COMMIT");
      return reply.code(201).send(h);
    } catch (err) {
      await client.query("ROLLBACK");
      throw err;
    } finally {
      client.release();
    }
  });

  // Partner/in tritt mit dem Einladungscode bei
  app.post("/households/join", async (req) => {
    const { invite_code } = z.object({ invite_code: z.string().min(4) }).parse(req.body);
    const { rows } = await db.query("SELECT id, name FROM households WHERE invite_code = $1", [invite_code]);
    if (!rows[0]) throw notFound("Haushalt");
    await db.query(
      "INSERT INTO household_members (household_id, user_id) VALUES ($1, $2) ON CONFLICT DO NOTHING",
      [rows[0].id, userId(req)],
    );
    return rows[0];
  });

  // Alles, was ein Client zum Start braucht: Mitglieder, Themen, Kreise
  app.get("/households/:id", async (req) => {
    const { id } = idParam.parse(req.params);
    await requireMember(db, id, userId(req));
    const [h, members, topics, circles] = await Promise.all([
      db.query("SELECT id, name, invite_code, created_at FROM households WHERE id = $1", [id]),
      db.query(
        `SELECT u.id, u.display_name, u.email, m.role FROM household_members m
           JOIN users u ON u.id = m.user_id WHERE m.household_id = $1 ORDER BY m.joined_at`,
        [id],
      ),
      db.query("SELECT id, name, icon, color, sort_order FROM topics WHERE household_id = $1 ORDER BY sort_order", [id]),
      db.query("SELECT id, name, icon, sort_order FROM circles WHERE household_id = $1 ORDER BY sort_order", [id]),
    ]);
    return { ...h.rows[0], members: members.rows, topics: topics.rows, circles: circles.rows };
  });
}
