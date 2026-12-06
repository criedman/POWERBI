import "dotenv/config";
import { loadConfig } from "./config.js";
import { createPool } from "./db.js";
import { runMigrations } from "./migrate.js";
import { buildApp } from "./app.js";

const config = loadConfig();
const db = createPool(config.DATABASE_URL);
await runMigrations(db);
const app = await buildApp({ config, db, logger: true });

const shutdown = async () => {
  await app.close();
  await db.end();
  process.exit(0);
};
process.on("SIGINT", shutdown);
process.on("SIGTERM", shutdown);

await app.listen({ port: config.PORT, host: config.HOST });
