import type { FastifyInstance, FastifyReply, FastifyRequest } from "fastify";
import fastifyJwt from "@fastify/jwt";
import { z } from "zod";
import type { Config } from "./config.js";
import type { Db } from "./db.js";

declare module "@fastify/jwt" {
  interface FastifyJWT {
    payload: { sub: string; purpose?: string };
    user: { sub: string; purpose?: string };
  }
}

declare module "fastify" {
  interface FastifyInstance {
    authenticate: (req: FastifyRequest, reply: FastifyReply) => Promise<void>;
  }
}

export function userId(req: FastifyRequest): string {
  return req.user.sub;
}

export async function registerAuth(app: FastifyInstance, config: Config, db: Db) {
  await app.register(fastifyJwt, { secret: config.JWT_SECRET, sign: { expiresIn: "30d" } });

  app.decorate("authenticate", async (req: FastifyRequest, reply: FastifyReply) => {
    try {
      await req.jwtVerify();
      if (req.user.purpose) throw new Error("falscher Token-Typ");
    } catch {
      return reply.code(401).send({ error: "Nicht angemeldet" });
    }
  });

  // Lokale Entwicklung: Anmeldung nur per E-Mail. In Produktion ersetzt durch
  // Sign in with Apple / Microsoft (Identity-Token prüfen, dann gleiches Upsert).
  if (config.DEV_LOGIN) {
    const body = z.object({ email: z.email(), display_name: z.string().min(1).max(80) });
    app.post("/auth/dev-login", async (req) => {
      const { email, display_name } = body.parse(req.body);
      const { rows } = await db.query(
        `INSERT INTO users (email, display_name) VALUES (lower($1), $2)
         ON CONFLICT (email) DO UPDATE SET display_name = EXCLUDED.display_name
         RETURNING id, email, display_name`,
        [email, display_name],
      );
      const user = rows[0];
      return { token: app.jwt.sign({ sub: user.id }), user };
    });
  }

  app.get("/me", { onRequest: [app.authenticate] }, async (req) => {
    const { rows } = await db.query(
      `SELECT u.id, u.email, u.display_name,
              EXISTS (SELECT 1 FROM microsoft_tokens t WHERE t.user_id = u.id) AS outlook_connected
         FROM users u WHERE u.id = $1`,
      [userId(req)],
    );
    return rows[0];
  });
}
