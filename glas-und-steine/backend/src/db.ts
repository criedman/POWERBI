import pg from "pg";

// DATE-Spalten als "YYYY-MM-DD" lassen statt in lokale JS-Dates umzurechnen
pg.types.setTypeParser(1082, (value: string) => value);

export type Db = pg.Pool;

export function createPool(connectionString: string): Db {
  return new pg.Pool({ connectionString, max: 10 });
}
