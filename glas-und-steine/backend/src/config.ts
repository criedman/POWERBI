import { z } from "zod";

const envSchema = z.object({
  PORT: z.coerce.number().int().default(3000),
  HOST: z.string().default("0.0.0.0"),
  DATABASE_URL: z.string().min(1),
  CORS_ORIGINS: z.string().default(""),
  JWT_SECRET: z.string().min(32, "JWT_SECRET muss mindestens 32 Zeichen lang sein"),
  DEV_LOGIN: z
    .string()
    .optional()
    .transform((v) => v === "true"),
  TOKEN_ENCRYPTION_KEY: z.string().optional().default(""),
  MS_CLIENT_ID: z.string().optional().default(""),
  MS_CLIENT_SECRET: z.string().optional().default(""),
  MS_TENANT: z.string().default("common"),
  MS_REDIRECT_URI: z.string().optional().default(""),
});

export type Config = z.infer<typeof envSchema>;

export function loadConfig(env: NodeJS.ProcessEnv = process.env): Config {
  return envSchema.parse(env);
}

export function microsoftConfigured(config: Config): boolean {
  return Boolean(
    config.MS_CLIENT_ID && config.MS_CLIENT_SECRET && config.MS_REDIRECT_URI && config.TOKEN_ENCRYPTION_KEY,
  );
}
