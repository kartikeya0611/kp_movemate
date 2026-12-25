// Run from the repo root: node --test "inbox/*.test.js"
// All data and keys here are made up.
import { test } from "node:test";
import assert from "node:assert/strict";
import { timingSafeEqual } from "node:crypto";
import worker from "./worker.js";
import { makeD1 } from "./fake-d1.js";

// Cloudflare has this comparison built in; Node keeps it in another place.
crypto.subtle.timingSafeEqual ??= timingSafeEqual;

// Keep what the inbox logs, so it stays out of the test output and can be checked.
const logged = [];
console.log = (...parts) => logged.push(parts.join(" "));

const APP_KEY = "app-key-for-tests-0000000000000000";
const MUSE_KEY = "muse-key-for-tests-000000000000000";
const NOW = Date.UTC(2026, 0, 9, 10, 30);

function makeEnv(extra = {}) {
  return { DB: makeD1(), APP_KEY, MUSE_KEY, now: () => NOW, ...extra };
}

// Sends one request. `body` is turned into JSON unless it is already text.
async function send(env, path, body, { method = "POST", key = APP_KEY, headers = {} } = {}) {
  const request = new Request(`https://inbox.example${path}`, {
    method,
    headers: { ...(key && { Authorization: `Bearer ${key}` }), ...headers },
    body: method === "GET" ? undefined : typeof body === "string" ? body : JSON.stringify(body ?? {}),
  });
  const response = await worker.fetch(request, env);
  return { status: response.status, body: await response.json() };
}

const workout = (id, fingerprint = "f1") => ({
  id,
  startedAt: 1767600000,
  fingerprint,
  json: JSON.stringify({ title: `Made-up workout ${id}` }),
});
const document = (name, fingerprint = "f1") => ({ name, fingerprint, json: `{"made":"up ${name}"}` });
const checklist = (workouts, documents = { plan: "f1", body: "f1" }) => ({
  workouts: workouts.map(({ id, fingerprint }) => ({ id, fingerprint })),
  documents,
});

async function rows(env, sql) {
  return (await env.DB.prepare(sql).all()).results;
}
const storedWorkouts = (env) => rows(env, "SELECT * FROM workouts ORDER BY id");
const storedDocuments = (env) => rows(env, "SELECT * FROM documents ORDER BY name");
const lastSynced = async (env) =>
  (await rows(env, "SELECT value FROM state WHERE key = 'last_synced_at'"))[0]?.value;

// An env that already holds workouts w1 and w2 and both documents.
async function filledEnv() {
  const env = makeEnv();
  const items = { workouts: [workout("w1"), workout("w2")], documents: [document("plan"), document("body")] };
  assert.equal((await send(env, "/app/items", items)).status, 200);
  return env;
}

async function addPlan(env, receipt, { receivedAt = "2026-01-09T08:00:00.000Z", status = "waiting" } = {}) {
  await send(env, "/app/sync", checklist([])); // makes the tables
  await env.DB.prepare("INSERT INTO plans VALUES (?, ?, 'hash', ?, ?, '')")
    .bind(receipt, receivedAt, `{"made":"up ${receipt}"}`, status)
    .run();
}

test("setup: missing or weak settings are reported", async () => {
  const broken = [
    { DB: undefined },
    { APP_KEY: undefined },
    { MUSE_KEY: undefined },
    { APP_KEY: "short" },
    { MUSE_KEY: "x".repeat(31) },
    { MUSE_KEY: APP_KEY },
  ];
  for (const settings of broken) {
    const reply = await send(makeEnv(settings), "/app/sync", checklist([]));
    assert.equal(reply.status, 500, JSON.stringify(Object.keys(settings)));
    assert.match(reply.body.error, /Setup not finished/);
  }
});

test("keys: only the app's key opens the app's door", async () => {
  const env = makeEnv();
  const body = checklist([]);
  assert.equal((await send(env, "/app/sync", body, { key: null })).status, 401);
  assert.equal((await send(env, "/app/sync", body, { key: "wrong-key" })).status, 401);
  assert.equal((await send(env, "/app/sync", body, { key: MUSE_KEY })).status, 401);
  const foreign = { headers: { Origin: "https://elsewhere.example" } };
  assert.equal((await send(env, "/app/sync", body, foreign)).status, 403);
  assert.equal((await send(env, "/app/sync", body, { method: "GET" })).status, 405);
  assert.equal((await send(env, "/app/nothing", body)).status, 404);
  assert.equal((await send(env, "/nothing", body)).status, 404);
  assert.equal((await send(env, "/nothing", body, { key: null })).status, 401);
  // Muse's door: its own key only. Nothing is behind it yet.
  assert.equal((await send(env, "/mcp", body, { key: MUSE_KEY })).status, 404);
  assert.equal((await send(env, "/mcp", body)).status, 401);
});

test("first sync asks for everything, and a complete one is remembered", async () => {
  const env = makeEnv();
  const sync = checklist([workout("w1"), workout("w2")]);

  const first = await send(env, "/app/sync", sync);
  assert.equal(first.status, 200);
  assert.deepEqual(first.body.needWorkouts.sort(), ["w1", "w2"]);
  assert.deepEqual(first.body.needDocuments.sort(), ["body", "plan"]);
  assert.deepEqual(first.body.plans, []);
  assert.equal(await lastSynced(env), undefined);

  const items = { workouts: [workout("w1"), workout("w2")], documents: [document("plan"), document("body")] };
  assert.deepEqual(await send(env, "/app/items", items), { status: 200, body: { stored: 4 } });
  assert.equal((await storedWorkouts(env))[0].json, workout("w1").json);
  assert.equal((await storedWorkouts(env))[0].started_at, 1767600000);

  const second = await send(env, "/app/sync", sync);
  assert.deepEqual(second.body, { needWorkouts: [], needDocuments: [], plans: [] });
  assert.equal(await lastSynced(env), "2026-01-09T10:30:00.000Z");
});

test("a sync that still needs items leaves last_synced_at alone", async () => {
  const env = await filledEnv();
  const complete = checklist([workout("w1"), workout("w2")]);
  await send(env, "/app/sync", complete);
  const before = await lastSynced(env);
  env.now = () => NOW + 60_000;

  await send(env, "/app/sync", checklist([workout("w1"), workout("w2", "f2")]));
  assert.equal(await lastSynced(env), before);
  await send(env, "/app/sync", checklist([workout("w1"), workout("w2")], { plan: "f2", body: "f1" }));
  assert.equal(await lastSynced(env), before);
  await send(env, "/app/sync", complete);
  assert.equal(await lastSynced(env), "2026-01-09T10:31:00.000Z");
});

test("an edited workout is asked for again", async () => {
  const env = await filledEnv();
  const reply = await send(env, "/app/sync", checklist([workout("w1"), workout("w2", "f2")], { plan: "f2", body: "f1" }));
  assert.deepEqual(reply.body.needWorkouts, ["w2"]);
  assert.deepEqual(reply.body.needDocuments, ["plan"]);
});

test("a deleted workout is removed", async () => {
  const env = await filledEnv();
  await send(env, "/app/sync", checklist([workout("w2")]));
  assert.deepEqual((await storedWorkouts(env)).map((row) => row.id), ["w2"]);
});

test("a well-formed empty list empties workouts", async () => {
  const env = await filledEnv();
  const reply = await send(env, "/app/sync", checklist([]));
  assert.equal(reply.status, 200);
  assert.deepEqual(await storedWorkouts(env), []);
  assert.equal((await storedDocuments(env)).length, 2);
});

test("a broken sync request is refused and deletes nothing", async () => {
  const env = await filledEnv();
  const before = await storedWorkouts(env);
  const documents = { plan: "f1", body: "f1" };
  const broken = [
    {},
    "null",
    { workouts: null, documents },
    { workouts: {}, documents },
    { workouts: [null], documents },
    { workouts: [{ fingerprint: "f1" }], documents },
    { workouts: [{ id: "w1" }], documents },
    { workouts: [{ id: 1, fingerprint: "f1" }], documents },
    { workouts: [] },
    { workouts: [], documents: null },
    { workouts: [], documents: [] },
    { workouts: [], documents: { plan: 1 } },
    { workouts: [], documents: { notes: "f1" } },
    '{"workouts":[],"documents":{"plan":"f1"',
  ];
  for (const body of broken) {
    assert.equal((await send(env, "/app/sync", body)).status, 400, JSON.stringify(body));
  }
  assert.deepEqual(await storedWorkouts(env), before);
});

test("items twice stores one row, with the newest content", async () => {
  const env = makeEnv();
  await send(env, "/app/items", { workouts: [workout("w1")], documents: [document("plan")] });
  await send(env, "/app/items", { workouts: [workout("w1", "f2")], documents: [document("plan", "f2")] });
  assert.deepEqual((await storedWorkouts(env)).map((row) => row.fingerprint), ["f2"]);
  assert.deepEqual((await storedDocuments(env)).map((row) => row.fingerprint), ["f2"]);
});

test("bad or oversized items are refused and nothing is stored", async () => {
  const env = makeEnv();
  await send(env, "/app/sync", checklist([])); // makes the tables
  const good = workout("w1");
  const many = Array.from({ length: 26 }, (_, i) => workout(`w${i}`));
  const huge = { ...good, json: "x".repeat(1_000_001) };
  const refused = [
    [413, { workouts: many, documents: [] }],
    [413, { workouts: [huge], documents: [] }],
    [400, { workouts: [good], documents: [document("notes")] }],
    [400, { workouts: [good] }],
    [400, { documents: [] }],
    [400, { workouts: [good, { ...good, id: undefined }], documents: [] }],
    [400, { workouts: [{ ...good, startedAt: 1767600000.5 }], documents: [] }],
    [400, { workouts: [{ ...good, startedAt: "1767600000" }], documents: [] }],
    [400, { workouts: [{ ...good, fingerprint: "" }], documents: [] }],
    [400, { workouts: [{ ...good, json: {} }], documents: [] }],
    [400, { workouts: [good], documents: [{ name: "plan", fingerprint: "f1" }] }],
    [400, '{"workouts":['],
  ];
  for (const [status, body] of refused) {
    assert.equal((await send(env, "/app/items", body)).status, status, JSON.stringify(body).slice(0, 80));
  }
  assert.deepEqual(await storedWorkouts(env), []);
  assert.deepEqual(await storedDocuments(env), []);

  const full = { workouts: many.slice(0, 25), documents: [] };
  assert.deepEqual(await send(env, "/app/items", full), { status: 200, body: { stored: 25 } });
});

test("sync returns only waiting plans, oldest first", async () => {
  const env = makeEnv();
  await addPlan(env, "newer", { receivedAt: "2026-01-09T09:00:00.000Z" });
  await addPlan(env, "done", { status: "applied" });
  await addPlan(env, "older");
  const reply = await send(env, "/app/sync", checklist([]));
  assert.deepEqual(reply.body.plans, [
    { receipt: "older", receivedAt: "2026-01-09T08:00:00.000Z", json: '{"made":"up older"}' },
    { receipt: "newer", receivedAt: "2026-01-09T09:00:00.000Z", json: '{"made":"up newer"}' },
  ]);
});

test("plans/result updates status and detail", async () => {
  const env = makeEnv();
  await addPlan(env, "r1");
  const result = { receipt: "r1", status: "rejected", detail: "made-up reason" };
  assert.deepEqual(await send(env, "/app/plans/result", result), { status: 200, body: { ok: true } });
  assert.deepEqual(await rows(env, "SELECT status, detail FROM plans"), [
    { status: "rejected", detail: "made-up reason" },
  ]);
  assert.deepEqual((await send(env, "/app/sync", checklist([]))).body.plans, []);
  for (const status of ["applied", "unchanged", "undone"]) {
    assert.equal((await send(env, "/app/plans/result", { ...result, status })).status, 200, status);
  }
});

test("plans/result refuses an unknown receipt or status", async () => {
  const env = makeEnv();
  await addPlan(env, "r1");
  const result = { receipt: "r1", status: "applied", detail: "" };
  assert.equal((await send(env, "/app/plans/result", { ...result, receipt: "r2" })).status, 404);
  for (const bad of [{ status: "waiting" }, { status: "other" }, { receipt: 1 }, { detail: null }]) {
    assert.equal((await send(env, "/app/plans/result", { ...result, ...bad })).status, 400, JSON.stringify(bad));
  }
  assert.deepEqual(await rows(env, "SELECT status FROM plans"), [{ status: "waiting" }]);
});

test("logs: no key or content is written", async () => {
  const env = makeEnv();
  await addPlan(env, "secret-receipt");
  logged.length = 0;

  const item = { ...workout("secret-id"), json: '{"title":"secret-title","note":"secret-note"}' };
  await send(env, "/app/items", { workouts: [item], documents: [{ ...document("plan"), json: '"secret-json"' }] });
  await send(env, "/app/sync", checklist([item]));
  await send(env, "/app/sync", '{"note":"secret-note"');
  await send(env, "/app/items", { workouts: [item], documents: [document("secret-name")] });
  await send(env, "/app/plans/result", { receipt: "secret-receipt", status: "applied", detail: "secret-detail" });
  await send(env, "/app/sync", checklist([]), { key: "secret-wrong-key" });
  await send(env, `/app/${APP_KEY}`, {});

  assert.equal(logged.length, 7);
  const all = logged.join("\n");
  for (const secret of ["secret", APP_KEY, MUSE_KEY, "Made-up", "f1"]) {
    assert.ok(!all.includes(secret), `the log contains ${secret}`);
  }
});
