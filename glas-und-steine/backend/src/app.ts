import Fastify, { type FastifyError } from "fastify";
import cors from "@fastify/cors";
import { ZodError } from "zod";
import { microsoftConfigured, type Config } from "./config.js";
import type { Db } from "./db.js";
import { registerAuth } from "./auth.js";
import { makeCipher } from "./crypto.js";
import { HttpError } from "./errors.js";
import { createGraphProvider, GraphError, type CalendarProvider } from "./calendar/graph.js";
import { householdRoutes } from "./routes/households.js";
import { catalogRoutes } from "./routes/catalog.js";
import { itemRoutes } from "./routes/items.js";
import { glassRoutes } from "./routes/glass.js";
import { calendarRoutes } from "./routes/calendar.js";

export interface AppOptions {
  config: Config;
  db: Db;
  /** Für Tests überschreibbar; sonst Microsoft Graph, wenn konfiguriert. */
  calendarProvider?: CalendarProvider | null;
  logger?: boolean;
}

export async function buildApp({ config, db, calendarProvider, logger = false }: AppOptions) {
  const app = Fastify({ logger });

  await app.register(cors, {
    origin: config.CORS_ORIGINS ? config.CORS_ORIGINS.split(",").map((s) => s.trim()) : false,
  });

  app.setErrorHandler((err: FastifyError | Error, req, reply) => {
    if (err instanceof ZodError) {
      return reply.code(400).send({ error: "Ungültige Eingabe", issues: err.issues });
    }
    if (err instanceof HttpError) return reply.code(err.statusCode).send({ error: err.message });
    if (err instanceof GraphError) {
      req.log.warn(err);
      return reply.code(502).send({ error: "Outlook/Microsoft Graph hat einen Fehler gemeldet" });
    }
    const status = (err as FastifyError).statusCode;
    if (status && status < 500) return reply.code(status).send({ error: err.message });
    req.log.error(err);
    return reply.code(500).send({ error: "Interner Fehler" });
  });

  app.get("/health", async () => {
    await db.query("SELECT 1");
    return { ok: true };
  });

  await registerAuth(app, config, db);

  const provider =
    calendarProvider !== undefined ? calendarProvider : microsoftConfigured(config) ? createGraphProvider(config) : null;
  const cipher = config.TOKEN_ENCRYPTION_KEY ? makeCipher(config.TOKEN_ENCRYPTION_KEY) : null;

  await app.register(householdRoutes, { db });
  await app.register(catalogRoutes, { db });
  await app.register(itemRoutes, { db });
  await app.register(glassRoutes, { db });
  await app.register(calendarRoutes, { db, provider, cipher });

  return app;
}
