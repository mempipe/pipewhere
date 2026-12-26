import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { once } from "node:events";
import { createInterface } from "node:readline";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";

import { startInstance, type TestInstance } from "./harness.ts";

let instance: TestInstance;

before(async () => {
  instance = await startInstance();
});

after(() => instance.close());

test("Auth outlives an idle connection PostgreSQL closes", { timeout: 30_000 }, async (t) => {
  const { env, adminPool } = instance;
  // Tells the server's connections from the harness's own.
  const databaseUrl = new URL(env.databaseUrl);
  databaseUrl.searchParams.set("application_name", "auth-under-test");
  const server = spawn(
    process.execPath,
    [fileURLToPath(new URL("../src/server.ts", import.meta.url))],
    {
      env: {
        ...process.env,
        DATABASE_URL: databaseUrl.toString(),
        BETTER_AUTH_SECRET: env.secret,
        AUTH_URL: env.authUrl,
        WEB_URL: env.webUrl,
        PORT: "0",
      },
      stdio: ["ignore", "pipe", "pipe"],
    },
  );
  t.after(() => server.kill());
  const exited = once(server, "exit").then(() => assert.fail("Auth exited"));
  exited.catch(() => {});

  const [listening] = await Promise.race([
    once(createInterface({ input: server.stdout }), "line"),
    exited,
  ]);
  const keys = `http://127.0.0.1:${listening.split(" ").at(-1)}/api/auth/jwks`;
  assert.equal((await fetch(keys)).status, 200);

  const logged = once(createInterface({ input: server.stderr }), "line");
  const { rowCount } = await adminPool.query(
    `SELECT pg_terminate_backend(pid) FROM pg_stat_activity
     WHERE datname = current_database() AND application_name = 'auth-under-test'`,
  );
  assert.ok(rowCount, "Auth had no idle connection to close");
  const [line] = await Promise.race([logged, exited]);
  assert.match(line, /terminating connection/);

  assert.equal((await fetch(keys)).status, 200);
});
