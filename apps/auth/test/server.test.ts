import assert from "node:assert/strict";
import { type ChildProcess, spawn } from "node:child_process";
import { once } from "node:events";
import { type AddressInfo, connect, createServer, type Socket } from "node:net";
import { createInterface } from "node:readline";
import { pipeline } from "node:stream";
import { text } from "node:stream/consumers";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";

import pg from "pg";

import { startInstance, type TestInstance } from "./harness.ts";

let instance: TestInstance;
let server: ChildProcess;
let keys: string;

// Auth reaches PostgreSQL through this proxy, so a test can cut Auth's
// connections as a crash does, without a crash on the server every test shares.
const connections = new Set<Socket>();
const proxy = createServer((socket) => {
  const { host, port } = new pg.Client({ connectionString: instance.env.databaseUrl });
  pipeline(socket, connect(port, host), socket, () => {});
  connections.add(socket);
  socket.on("close", () => connections.delete(socket));
});

before(async () => {
  instance = await startInstance();
  await once(proxy.listen(0, "127.0.0.1"), "listening");
  const databaseUrl = new URL(instance.env.databaseUrl);
  databaseUrl.hostname = "127.0.0.1";
  databaseUrl.port = String((proxy.address() as AddressInfo).port);
  server = spawn(process.execPath, [fileURLToPath(new URL("../src/server.ts", import.meta.url))], {
    env: {
      ...process.env,
      DATABASE_URL: databaseUrl.toString(),
      BETTER_AUTH_SECRET: instance.env.secret,
      AUTH_URL: instance.env.authUrl,
      WEB_URL: instance.env.webUrl,
      PORT: "0",
    },
    stdio: ["ignore", "pipe", "pipe"],
  });
  const { value: listening } = await createInterface({ input: server.stdout! })
    [Symbol.asyncIterator]()
    .next();
  if (!listening) assert.fail(`Auth did not start: ${await text(server.stderr!)}`);
  keys = `http://127.0.0.1:${listening.split(" ").at(-1)}/api/auth/jwks`;
});

after(async () => {
  server.kill();
  proxy.close();
  await instance.close();
});

test("Auth outlives an idle database connection", { timeout: 30_000 }, async () => {
  assert.equal((await fetch(keys)).status, 200);
  const logged = once(createInterface({ input: server.stderr! }), "line");
  for (const socket of connections) socket.destroy();
  assert.match((await logged)[0], /lost an idle database connection/);
  assert.equal((await fetch(keys)).status, 200);
});

test("Auth outlives a database connection in use", { timeout: 30_000 }, async () => {
  assert.equal((await fetch(keys)).status, 200);
  for (const socket of connections) socket.once("data", () => socket.destroy());
  assert.equal((await fetch(keys)).status, 500);
  assert.equal((await fetch(keys)).status, 200);
});
