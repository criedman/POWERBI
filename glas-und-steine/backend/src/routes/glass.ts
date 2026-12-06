import type { FastifyInstance } from "fastify";
import { z } from "zod";
import type { Db } from "../db.js";
import { userId } from "../auth.js";
import { requireMember } from "../access.js";
import { badRequest } from "../errors.js";
import { SIZES } from "./items.js";

/**
 * „Das Glas“: wie voll ist ein Zeitraum mit großen Steinen, kleinen Steinen und Sand?
 * Liefert pro Größe die eingeplante Zeit (auf den Zeitraum zugeschnitten) und
 * wie viele offene Einträge noch ohne Termin sind.
 */
export async function glassRoutes(app: FastifyInstance, { db }: { db: Db }) {
  app.addHook("onRequest", app.authenticate);

  app.get("/households/:hid/glass", async (req) => {
    const { hid } = z.object({ hid: z.uuid() }).parse(req.params);
    const uid = userId(req);
    await requireMember(db, hid, uid);
    const { from, to } = z
      .object({ from: z.iso.datetime({ offset: true }), to: z.iso.datetime({ offset: true }) })
      .parse(req.query);
    if (new Date(to) <= new Date(from)) throw badRequest("'to' muss nach 'from' liegen");

    const visible = "household_id = $1 AND deleted_at IS NULL AND (NOT is_private OR created_by = $2)";
    const scheduled = await db.query(
      `SELECT size,
              count(*)::int AS count,
              coalesce(sum(extract(epoch FROM
                least(coalesce(scheduled_end, scheduled_start + interval '1 hour'), $4::timestamptz)
                - greatest(scheduled_start, $3::timestamptz)) / 60), 0)::int AS minutes
         FROM items
        WHERE ${visible} AND size IS NOT NULL AND scheduled_start IS NOT NULL
          AND scheduled_start < $4
          AND coalesce(scheduled_end, scheduled_start + interval '1 hour') > $3
        GROUP BY size`,
      [hid, uid, from, to],
    );
    const open = await db.query(
      `SELECT coalesce(size::text, 'inbox') AS size, count(*)::int AS count
         FROM items
        WHERE ${visible} AND status <> 'done' AND scheduled_start IS NULL
        GROUP BY 1`,
      [hid, uid],
    );

    const totalMinutes = Math.round((new Date(to).getTime() - new Date(from).getTime()) / 60000);
    const layers = SIZES.map((size) => {
      const s = scheduled.rows.find((r) => r.size === size);
      return {
        size,
        scheduled_count: s?.count ?? 0,
        scheduled_minutes: s?.minutes ?? 0,
        unscheduled_open: open.rows.find((r) => r.size === size)?.count ?? 0,
      };
    });
    const bigRocksOpen = layers[0].unscheduled_open;
    const sandScheduled = layers[2].scheduled_count;

    return {
      from,
      to,
      total_minutes: totalMinutes,
      layers,
      inbox_count: open.rows.find((r) => r.size === "inbox")?.count ?? 0,
      // Hinweis fürs Wochen-Ritual: Sand wird verplant, während große Steine noch offen sind
      hint:
        bigRocksOpen > 0 && sandScheduled > 0
          ? "Es sind noch große Steine ohne Termin – plane sie ein, bevor der Sand das Glas füllt."
          : null,
    };
  });
}
