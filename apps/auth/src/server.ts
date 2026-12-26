import { serve } from "@hono/node-server";
import pg from "pg";

import { createApp } from "./app.ts";
import { createAuth } from "./auth.ts";
import { readEnv } from "./env.ts";

const env = readEnv();
const pool = new pg.Pool({ connectionString: env.databaseUrl });
// An unhandled `error` event ends the process. The pool emits one for an idle
// connection that PostgreSQL closes, and opens another when it is next needed.
pool.on("error", (error) => {
  console.error(`auth lost an idle database connection: ${error.message}`);
});
// A connection in use emits its own when PostgreSQL crashes. Its query also
// fails, which reports the error to the request.
pool.on("connect", (client) => {
  client.on("error", () => {});
});
const app = createApp(createAuth(pool, env), env);
const port = Number(process.env.PORT ?? 3001);

serve({ fetch: app.fetch, port }, (address) => {
  console.log(`auth listening on ${address.port}`);
});
