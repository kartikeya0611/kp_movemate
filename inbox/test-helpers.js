// Shared by the inbox tests. All data and keys here are made up.
import assert from "node:assert/strict";
import { timingSafeEqual } from "node:crypto";
import worker from "./worker.js";
import { makeD1 } from "./fake-d1.js";

// Cloudflare has this comparison built in; Node keeps it in another place.
crypto.subtle.timingSafeEqual ??= timingSafeEqual;

// Keep what the inbox logs, so it stays out of the test output and can be checked.
export const logged = [];
console.log = (...parts) => logged.push(parts.join(" "));

export const APP_KEY = "app-key-for-tests-0000000000000000";
export const MUSE_KEY = "muse-key-for-tests-000000000000000";
export const NOW = Date.UTC(2026, 0, 9, 10, 30);

export function makeEnv(extra = {}) {
  return { DB: makeD1(), APP_KEY, MUSE_KEY, now: () => NOW, ...extra };
}

// Sends one request. `body` is turned into JSON unless it is already text.
export async function send(env, path, body, { method = "POST", key = APP_KEY, headers = {} } = {}) {
  const request = new Request(`https://inbox.example${path}`, {
    method,
    headers: { ...(key && { Authorization: `Bearer ${key}` }), ...headers },
    body: method === "GET" ? undefined : typeof body === "string" ? body : JSON.stringify(body ?? {}),
  });
  const response = await worker.fetch(request, env);
  const text = await response.text();
  return { status: response.status, body: text === "" ? null : JSON.parse(text) };
}

export const workout = (id, fingerprint = "f1") => ({
  id,
  startedAt: 1767600000,
  fingerprint,
  json: JSON.stringify({ title: `Made-up workout ${id}` }),
});
export const document = (name, fingerprint = "f1") => ({ name, fingerprint, json: `{"made":"up ${name}"}` });
export const checklist = (workouts, documents = { plan: "f1", body: "f1" }) => ({
  workouts: workouts.map(({ id, fingerprint }) => ({ id, fingerprint })),
  documents,
});

export async function rows(env, sql) {
  return (await env.DB.prepare(sql).all()).results;
}
export const storedWorkouts = (env) => rows(env, "SELECT * FROM workouts ORDER BY id");
export const storedDocuments = (env) => rows(env, "SELECT * FROM documents ORDER BY name");
export const lastSynced = async (env) =>
  (await rows(env, "SELECT value FROM state WHERE key = 'last_synced_at'"))[0]?.value;

// An env that already holds workouts w1 and w2 and both documents.
export async function filledEnv() {
  const env = makeEnv();
  const items = { workouts: [workout("w1"), workout("w2")], documents: [document("plan"), document("body")] };
  assert.equal((await send(env, "/app/items", items)).status, 200);
  return env;
}

export async function addPlan(env, receipt, { receivedAt = "2026-01-09T08:00:00.000Z", status = "waiting" } = {}) {
  await send(env, "/app/sync", checklist([])); // makes the tables
  await env.DB.prepare("INSERT INTO plans VALUES (?, ?, 'hash', ?, ?, '')")
    .bind(receipt, receivedAt, `{"made":"up ${receipt}"}`, status)
    .run();
}
