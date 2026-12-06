import type { Db } from "./db.js";
import { forbidden, notFound } from "./errors.js";

export async function requireMember(db: Db, householdId: string, userId: string): Promise<void> {
  const { rowCount } = await db.query(
    "SELECT 1 FROM household_members WHERE household_id = $1 AND user_id = $2",
    [householdId, userId],
  );
  if (!rowCount) throw forbidden();
}

/** Lädt einen Eintrag, prüft Haushalts-Mitgliedschaft und Privat-Flag. */
export async function loadItemForUser(db: Db, itemId: string, userId: string) {
  const { rows } = await db.query(
    `SELECT i.* FROM items i
       JOIN household_members m ON m.household_id = i.household_id AND m.user_id = $2
      WHERE i.id = $1 AND i.deleted_at IS NULL
        AND (NOT i.is_private OR i.created_by = $2)`,
    [itemId, userId],
  );
  if (!rows[0]) throw notFound();
  return rows[0];
}
