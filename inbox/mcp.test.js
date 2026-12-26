// Run from the repo root: node --test "inbox/*.test.js"
// Muse's door, /mcp.
import { test } from "node:test";
import assert from "node:assert/strict";
import { APP_KEY, MUSE_KEY, NOW, addPlan, checklist, logged, makeEnv, rows, send } from "./test-helpers.js";

const MODERN = "2026-07-28";
const TEN_MINUTES = 10 * 60_000;

const rpc = (method, params, id = 1) => ({ jsonrpc: "2.0", id, method, params });

// One request in the older style, the one Muse uses.
function mcp(env, message, options = {}) {
  return send(env, "/mcp", message, { key: MUSE_KEY, ...options });
}

// One request in the July 2026 style. `headers` overrides what the client would send.
function modern(env, method, params = {}, { version = MODERN, headers = {} } = {}) {
  const message = rpc(method, { ...params, _meta: { "io.modelcontextprotocol/protocolVersion": version } });
  return mcp(env, message, {
    headers: {
      "MCP-Protocol-Version": version,
      "Mcp-Method": method,
      ...(params.name && { "Mcp-Name": params.name }),
      ...headers,
    },
  });
}

// Calls a tool and unpacks the JSON inside its one text item.
async function tool(env, name, args) {
  const reply = await mcp(env, rpc("tools/call", { name, arguments: args }));
  assert.equal(reply.status, 200);
  const { content, isError } = reply.body.result;
  assert.equal(content.length, 1);
  assert.equal(content[0].type, "text");
  return { isError, value: JSON.parse(content[0].text) };
}

async function read(env, name, args) {
  const { isError, value } = await tool(env, name, args);
  assert.equal(isError, false, JSON.stringify(value));
  return value;
}

const row = (exercise = "Lat Pulldown", extra = {}) => ({
  exercise,
  targetSets: 3,
  repRangeLow: 8,
  repRangeHigh: 12,
  restSeconds: 150,
  notes: "",
  ...extra,
});
const exercise = (name = "Lat Pulldown", extra = {}) => ({
  name,
  primaryMuscles: ["lats"],
  equipment: "cable",
  isUnilateral: false,
  defaultRestSeconds: 150,
  formCues: ["Made-up cue"],
  ...extra,
});
const day = (name = "Pull", extra = {}) => ({ name, sortOrder: 1, exercises: [row()], ...extra });
const plan = (extra = {}) => ({ version: 1, exercises: [exercise()], planDays: [day()], ...extra });

const storedPlans = (env) => rows(env, "SELECT * FROM plans ORDER BY received_at, rowid").catch(() => []);
const waitingPlans = async (env) => (await send(env, "/app/sync", checklist([]))).body.plans;

async function sent(env, args = plan()) {
  const { isError, value } = await tool(env, "send_plan", args);
  assert.equal(isError, false, JSON.stringify(value));
  assert.equal(value.received, true);
  return value;
}

async function refused(env, args) {
  const { isError, value } = await tool(env, "send_plan", args);
  assert.equal(isError, true, JSON.stringify(value));
  return value.error;
}

// Puts workouts and documents in the inbox the way the phone does.
async function upload(env, { workouts = [], documents = {} }) {
  const items = {
    workouts: workouts.map((workout, i) => ({
      id: workout.id,
      startedAt: workout.startedAt,
      fingerprint: "f1",
      json: workout.json,
    })),
    documents: Object.entries(documents).map(([name, json]) => ({ name, fingerprint: "f1", json })),
  };
  assert.equal((await send(env, "/app/items", items)).status, 200);
}

// A made-up workout on the given day of January 2026.
function onDay(number) {
  const date = `2026-01-${String(number).padStart(2, "0")}`;
  return {
    id: `w${number}`,
    startedAt: Date.UTC(2026, 0, number, 7) / 1000,
    json: JSON.stringify({ date, title: `Made-up ${number}`, sets: [] }),
  };
}

// ---- The protocol ----

test("the app's key does not open Muse's door", async () => {
  const env = makeEnv();
  assert.equal((await mcp(env, rpc("tools/list"), { key: APP_KEY })).status, 401);
  assert.equal((await mcp(env, rpc("tools/list"), { key: null })).status, 401);
});

test("older style: initialize, ping and the version header", async () => {
  const env = makeEnv();
  const start = await mcp(env, rpc("initialize", { protocolVersion: "2025-06-18" }));
  assert.equal(start.status, 200);
  assert.equal(start.body.id, 1);
  assert.equal(start.body.result.protocolVersion, "2025-06-18");
  assert.deepEqual(start.body.result.serverInfo, { name: "workout-inbox", version: "1.0.0" });
  assert.deepEqual(start.body.result.capabilities, { tools: {} });
  assert.match(start.body.result.instructions, /kg/);

  const unknown = await mcp(env, rpc("initialize", { protocolVersion: "1999-01-01" }));
  assert.equal(unknown.body.result.protocolVersion, "2025-11-25");
  assert.deepEqual((await mcp(env, rpc("ping"))).body.result, {});

  const header = (version) => ({ headers: { "MCP-Protocol-Version": version } });
  assert.equal((await mcp(env, rpc("tools/list"), header("2025-11-25"))).status, 200);
  const bad = await mcp(env, rpc("tools/list"), header(MODERN));
  assert.equal(bad.status, 400);
  assert.equal(bad.body.error.code, -32602);
});

test("July 2026 style: discover, list and call", async () => {
  const env = makeEnv();
  const found = await modern(env, "server/discover");
  assert.equal(found.status, 200);
  assert.equal(found.body.result.resultType, "complete");
  assert.deepEqual(found.body.result.supportedVersions, [MODERN, "2025-11-25", "2025-06-18", "2025-03-26"]);
  assert.equal(found.body.result._meta["io.modelcontextprotocol/serverInfo"].name, "workout-inbox");
  assert.equal(found.body.result.cacheScope, "private");

  assert.equal((await modern(env, "tools/list")).body.result.tools.length, 4);
  const call = await modern(env, "tools/call", { name: "get_plan", arguments: {} });
  assert.equal(call.body.result.resultType, "complete");
  assert.equal(call.body.result.isError, false);
});

test("July 2026 style: mismatched headers and unknown versions are refused", async () => {
  const env = makeEnv();
  const call = { name: "get_plan", arguments: {} };
  const mismatches = [
    ["tools/list", {}, { "MCP-Protocol-Version": "2025-11-25" }],
    ["tools/list", {}, { "Mcp-Method": "tools/call" }],
    ["tools/call", call, { "Mcp-Name": "send_plan" }],
  ];
  for (const [method, params, headers] of mismatches) {
    const reply = await modern(env, method, params, { headers });
    assert.equal(reply.status, 400);
    assert.equal(reply.body.error.code, -32020);
  }
  const future = await modern(env, "tools/list", {}, { version: "2030-01-01" });
  assert.equal(future.status, 400);
  assert.equal(future.body.error.code, -32022);
  assert.equal(future.body.error.data.requested, "2030-01-01");
});

test("unknown methods and tools are protocol errors", async () => {
  const env = makeEnv();
  const method = await mcp(env, rpc("resources/list"));
  assert.deepEqual([method.status, method.body.error.code], [200, -32601]);
  const modernMethod = await modern(env, "resources/list");
  assert.deepEqual([modernMethod.status, modernMethod.body.error.code], [404, -32601]);
  for (const name of ["delete_workouts", "toString", undefined]) {
    const reply = await mcp(env, rpc("tools/call", { name }));
    assert.deepEqual([reply.status, reply.body.error.code], [200, -32602], String(name));
  }
  const args = await mcp(env, rpc("tools/call", { name: "send_plan", arguments: [] }));
  assert.equal(args.body.error.code, -32602);
});

test("notifications get 202, GET gets 405, and bad messages are refused", async () => {
  const env = makeEnv();
  const note = await mcp(env, { jsonrpc: "2.0", method: "notifications/initialized" });
  assert.deepEqual([note.status, note.body], [202, null]);
  assert.equal((await mcp(env, undefined, { method: "GET" })).status, 405);
  for (const [status, code, message] of [
    [400, -32700, '{"jsonrpc":'],
    [400, -32600, "null"],
    [400, -32600, [rpc("ping")]],
    [400, -32600, { id: 1, method: "ping" }],
    [413, -32600, "x".repeat(1_000_001)],
  ]) {
    const reply = await mcp(env, message);
    assert.deepEqual([reply.status, reply.body.error.code], [status, code]);
  }
});

test("tools/list: four tools, only send_plan writes", async () => {
  const { tools } = (await mcp(makeEnv(), rpc("tools/list"))).body.result;
  assert.deepEqual(tools.map((t) => t.name), ["get_workouts", "get_plan", "get_body_measurements", "send_plan"]);
  assert.deepEqual(tools.map((t) => t.annotations.readOnlyHint), [true, true, true, false]);
  for (const t of tools) assert.equal(t.inputSchema.type, "object", t.name);
});

test("the descriptions tell Muse what it can't know otherwise", async () => {
  const { tools } = (await mcp(makeEnv(), rpc("tools/list"))).body.result;
  const about = (name) => tools.find((t) => t.name === name).description;
  assert.match(about("get_plan"), /only suggests removing days stays `waiting` until the user has answered.*don't send it again/);
  // The limits themselves are tested below, under send_plan.
  for (const limit of [
    "1 to 14 days", "1 to 30 exercises a day", "names up to 100 characters", "notes and form cues up to 1000",
    "sets 1 to 20", "reps 1 to 200", "rest 0 to 1800 seconds", "200 KB",
  ]) assert.ok(about("send_plan").includes(limit), limit);
});

test("the log names known tools and a cleaned-up client name", async () => {
  const env = makeEnv();
  const lastLine = () => JSON.parse(logged.at(-1));

  await mcp(env, rpc("tools/call", { name: "get_plan" }), { headers: { "User-Agent": "Made-Up-Agent/1.0" } });
  assert.deepEqual(lastLine(), {
    httpMethod: "POST", path: "/mcp", status: 200, client: "Made-Up-Agent/1.0", tool: "get_plan",
  });

  await mcp(env, rpc("initialize", { clientInfo: { name: `Made-up "client"\n{${"x".repeat(100)}` } }));
  assert.equal(lastLine().client, `Made-up client${"x".repeat(26)}`);

  await mcp(env, rpc("tools/call", { name: "made-up-tool" }));
  assert.equal(lastLine().tool, undefined);
});

// ---- Reading ----

test("before the first sync everything is empty, without errors", async () => {
  const env = makeEnv();
  assert.deepEqual(await read(env, "get_workouts", {}), {
    lastSyncedAt: null, version: 1, workouts: [], hasOlder: false,
  });
  assert.deepEqual(await read(env, "get_plan", {}), { lastSyncedAt: null, plan: null, plansYouSent: [] });
  assert.deepEqual(await read(env, "get_body_measurements"), { lastSyncedAt: null, measurements: [] });
});

test("reads pass on what the phone sent, with the time of the last sync", async () => {
  const env = makeEnv();
  const library = { version: 1, exercises: [exercise()], planDays: [day()] };
  const body = [{ date: "2026-01-09", weightKg: 71.5, waistCm: null }];
  const documents = { plan: JSON.stringify(library), body: JSON.stringify(body) };
  await upload(env, { documents });
  await send(env, "/app/sync", checklist([], { plan: "f1", body: "f1" }));

  const lastSyncedAt = "2026-01-09T10:30:00.000Z";
  assert.deepEqual(await read(env, "get_plan", {}), { lastSyncedAt, plan: library, plansYouSent: [] });
  assert.deepEqual(await read(env, "get_body_measurements", {}), { lastSyncedAt, measurements: body });
});

test("get_plan lists the latest five plans, newest first", async () => {
  const env = makeEnv();
  for (let i = 1; i <= 6; i++) {
    await addPlan(env, `r${i}`, { receivedAt: `2026-01-0${i}T08:00:00.000Z`, status: "applied" });
  }
  const { plansYouSent } = await read(env, "get_plan", {});
  assert.deepEqual(plansYouSent.map((p) => p.receipt), ["r6", "r5", "r4", "r3", "r2"]);
  assert.deepEqual(plansYouSent[0], {
    receipt: "r6", receivedAt: "2026-01-06T08:00:00.000Z", status: "applied", detail: "",
  });
});

test("get_workouts: newest first, ten unless asked, never more than 50", async () => {
  const env = makeEnv();
  const all = Array.from({ length: 25 }, (_, i) => onDay(i + 1));
  await upload(env, { workouts: all });

  const usual = await read(env, "get_workouts", {});
  assert.equal(usual.workouts.length, 10);
  assert.equal(usual.hasOlder, true);
  assert.deepEqual(usual.workouts[0], JSON.parse(onDay(25).json));
  assert.equal(usual.workouts[9].date, "2026-01-16");

  assert.equal((await read(env, "get_workouts", { limit: 1 })).workouts.length, 1);
  assert.equal((await read(env, "get_workouts", { limit: 24 })).hasOlder, true);
  assert.equal((await read(env, "get_workouts", { limit: 25 })).hasOlder, false);
  assert.equal((await read(env, "get_workouts", { limit: 50 })).workouts.length, 25);
});

test("get_workouts: from and to include their own day", async () => {
  const env = makeEnv();
  await upload(env, { workouts: [1, 2, 3, 4, 5].map(onDay) });
  const dates = async (args) => {
    const { workouts, hasOlder } = await read(env, "get_workouts", args);
    return { days: workouts.map((w) => Number(w.date.slice(-2))), hasOlder };
  };
  assert.deepEqual(await dates({ from: "2026-01-02", to: "2026-01-04" }), { days: [4, 3, 2], hasOlder: false });
  assert.deepEqual(await dates({ from: "2026-01-04" }), { days: [5, 4], hasOlder: false });
  assert.deepEqual(await dates({ to: "2026-01-02" }), { days: [2, 1], hasOlder: false });
  // hasOlder only counts older workouts that also match.
  assert.deepEqual(await dates({ from: "2026-01-03", limit: 3 }), { days: [5, 4, 3], hasOlder: false });
  assert.deepEqual(await dates({ from: "2026-01-02", limit: 3 }), { days: [5, 4, 3], hasOlder: true });
});

test("get_workouts: a bad limit or date names the field", async () => {
  const env = makeEnv();
  const bad = [
    ["limit", 0], ["limit", 51], ["limit", 2.5], ["limit", "5"],
    ["from", "yesterday"], ["from", "2026-1-9"], ["from", 20260109], ["to", "2026-02-30"], ["to", "2026-13-01"],
  ];
  for (const [field, value] of bad) {
    const reply = await tool(env, "get_workouts", { [field]: value });
    assert.equal(reply.isError, true, `${field} ${value}`);
    assert.ok(reply.value.error.startsWith(`${field}:`), reply.value.error);
  }
});

test("stored text that isn't JSON breaks neither reading nor sending", async () => {
  const env = makeEnv();
  const broken = { id: "w2", startedAt: onDay(2).startedAt, json: "{broken" };
  await addPlan(env, "bad"); // first: it syncs an empty list, which would delete the workouts
  await upload(env, { workouts: [onDay(1), broken], documents: { plan: "{broken", body: "{broken" } });
  await env.DB.prepare("UPDATE plans SET json = '{broken' WHERE receipt = 'bad'").run();

  const workouts = await read(env, "get_workouts", { from: "2026-01-01" });
  assert.deepEqual(workouts.workouts.map((w) => w.date), ["2026-01-01"]);
  assert.equal((await read(env, "get_workouts", {})).workouts.length, 1);
  assert.equal((await read(env, "get_plan", {})).plan, null);
  assert.deepEqual((await read(env, "get_body_measurements", {})).measurements, []);
  await sent(env);
});

// ---- send_plan ----

test("send_plan leaves a waiting plan for the app, cleaned up", async () => {
  const env = makeEnv();
  const args = {
    removeDays: ["  Upper "],
    planDays: [{
      extra: "dropped",
      exercises: [{ ...row("  Lat Pulldown ", { notes: "Slow 🐢 negatives", supersetGroup: 1 }), rpe: 8 }],
      notes: "Grip 💪",
      sortOrder: 2,
      name: " Pull ",
    }],
    exercises: [{ ...exercise(" Lat Pulldown "), video: "dropped" }],
    version: 1,
    comment: "dropped",
  };
  const reply = await sent(env, args);
  assert.match(reply.receipt, /^[0-9a-f]{8}$/);
  assert.match(reply.note, /next opens the app/);

  const [waiting] = await waitingPlans(env);
  assert.equal(waiting.receipt, reply.receipt);
  assert.equal(waiting.receivedAt, "2026-01-09T10:30:00.000Z");
  const expected = {
    version: 1,
    exercises: [exercise()],
    planDays: [{
      name: "Pull",
      sortOrder: 2,
      notes: "Grip 💪",
      exercises: [{ ...row("Lat Pulldown", { notes: "Slow 🐢 negatives" }), supersetGroup: 1 }],
    }],
    removeDays: ["Upper"],
  };
  assert.equal(waiting.json, JSON.stringify(expected));
});

test("send_plan accepts left-out optional fields and a removal on its own", async () => {
  const env = makeEnv();
  const bare = { exercise: "Lat Pulldown", targetSets: 1, restSeconds: 0 };
  await sent(env, plan({ planDays: [day("Pull", { exercises: [bare] })] }));
  await sent(env, { version: 1, exercises: [], planDays: [], removeDays: ["Upper"] });
  const [first, second] = (await waitingPlans(env)).map((p) => JSON.parse(p.json));
  assert.deepEqual(first.planDays[0], {
    name: "Pull",
    sortOrder: 1,
    notes: null,
    exercises: [{ ...bare, repRangeLow: null, repRangeHigh: null, notes: "", supersetGroup: null }],
  });
  assert.deepEqual(first.removeDays, []);
  assert.deepEqual(second.removeDays, ["Upper"]);
});

test("the seed plan is accepted as it is", async () => {
  const { readFileSync } = await import("node:fs");
  const seed = JSON.parse(readFileSync(new URL("../data/seed/plan.json", import.meta.url), "utf8"));
  await sent(makeEnv(), seed);
});

test("send_plan: values on the edge of every limit are accepted", async () => {
  const env = makeEnv();
  const name = "n".repeat(100);
  const flags = "🇮🇳".repeat(100); // 100 characters on screen, far more inside
  const text = "t".repeat(1000);
  const edge = {
    version: 1,
    exercises: [
      exercise(name, { defaultRestSeconds: 0, formCues: [text] }),
      exercise(flags, { defaultRestSeconds: 1800 }),
    ],
    planDays: Array.from({ length: 14 }, (_, i) =>
      day(i === 0 ? name : `Day ${i}`, {
        notes: text,
        exercises: i === 0
          ? Array.from({ length: 30 }, () => row(name, { notes: text }))
          : [
              row(name, { targetSets: 1, repRangeLow: 1, repRangeHigh: 1, restSeconds: 0 }),
              row(flags, { targetSets: 20, repRangeLow: 200, repRangeHigh: 200, restSeconds: 1800 }),
              row(name, { repRangeLow: null, repRangeHigh: 5 }),
            ],
      })),
  };
  await sent(env, edge);
});

test("send_plan: every limit is refused with its field, and nothing is stored", async () => {
  const env = makeEnv();
  const long = "n".repeat(101);
  const longText = "t".repeat(1001);
  // The third row of the first day, so the path shows the positions.
  const inRow = (extra) => plan({ planDays: [day("Pull", { exercises: [row(), row(), row("Lat Pulldown", extra)] })] });
  const rowField = (field) => `planDays[0].exercises[2].${field}`;
  const inDay = (extra) => plan({ planDays: [day("Pull", extra)] });
  const inLibrary = (extra) => plan({ exercises: [exercise("Lat Pulldown", extra)] });
  const days = (count) => Array.from({ length: count }, (_, i) => day(`Day ${i}`));
  const big = Array.from({ length: 201 }, (_, i) => exercise(`Extra ${i}`, { formCues: ["t".repeat(1000)] }));

  const cases = [
    ["version", plan({ version: 2 })],
    ["version", plan({ version: "1" })],
    ["exercises", plan({ exercises: undefined })],
    ["planDays", plan({ planDays: undefined })],
    ["planDays", plan({ planDays: [] })],
    ["planDays", plan({ planDays: [], removeDays: [] })],
    ["planDays", plan({ planDays: days(15) })],
    ["planDays[0]", plan({ planDays: [null] })],
    ["planDays[0].name", inDay({ name: "   " })],
    ["planDays[0].name", inDay({ name: long })],
    ["planDays[0].name", inDay({ name: 7 })],
    ["planDays[0].sortOrder", inDay({ sortOrder: undefined })],
    ["planDays[0].sortOrder", inDay({ sortOrder: 1.5 })],
    ["planDays[0].notes", inDay({ notes: longText })],
    ["planDays[0].notes", inDay({ notes: 3 })],
    ["planDays[0].exercises", inDay({ exercises: [] })],
    ["planDays[0].exercises", inDay({ exercises: Array.from({ length: 31 }, () => row()) })],
    ["planDays[1].name", plan({ planDays: [day("Pull"), day(" pULL ")] })],
    ["removeDays", plan({ removeDays: "Upper" })],
    ["removeDays[0]", plan({ removeDays: [""] })],
    ["removeDays[1]", plan({ removeDays: ["Upper", " PULL "] })],
    [rowField("exercise"), inRow({ exercise: "" })],
    [rowField("exercise"), inRow({ exercise: long })],
    [rowField("targetSets"), inRow({ targetSets: 0 })],
    [rowField("targetSets"), inRow({ targetSets: 21 })],
    [rowField("targetSets"), inRow({ targetSets: "3" })],
    [rowField("repRangeLow"), inRow({ repRangeLow: 0 })],
    [rowField("repRangeHigh"), inRow({ repRangeHigh: 201 })],
    [rowField("repRangeHigh"), inRow({ repRangeHigh: 8.5 })],
    [rowField("repRangeHigh"), inRow({ repRangeLow: 10, repRangeHigh: 9 })],
    [rowField("restSeconds"), inRow({ restSeconds: -1 })],
    [rowField("restSeconds"), inRow({ restSeconds: 1801 })],
    [rowField("restSeconds"), inRow({ restSeconds: undefined })],
    [rowField("notes"), inRow({ notes: longText })],
    [rowField("supersetGroup"), inRow({ supersetGroup: "A" })],
    ["exercises[0].name", inLibrary({ name: long })],
    ["exercises[0].primaryMuscles", inLibrary({ primaryMuscles: "lats" })],
    ["exercises[0].primaryMuscles[0]", inLibrary({ primaryMuscles: [1] })],
    ["exercises[0].equipment", inLibrary({ equipment: undefined })],
    ["exercises[0].isUnilateral", inLibrary({ isUnilateral: "no" })],
    ["exercises[0].defaultRestSeconds", inLibrary({ defaultRestSeconds: 1801 })],
    ["exercises[0].formCues", inLibrary({ formCues: undefined })],
    ["exercises[0].formCues[0]", inLibrary({ formCues: [longText] })],
    ["plan", plan({ exercises: big })],
  ];
  for (const [field, args] of cases) {
    const error = await refused(env, args);
    assert.ok(error.startsWith(`${field}: `), `expected ${field}, got: ${error}`);
  }
  assert.deepEqual(await storedPlans(env), []);
});

// The next tests are about the work done before a refusal: Cloudflare allows 10 ms a request.

test("oversized input is refused as a whole, before any of it is checked", async () => {
  const env = makeEnv();
  // Each also has a wrong value near the start, which must not be what gets reported.
  const bad = day("");
  const oversized = {
    "a very long note": plan({ planDays: [bad, day("Legs", { notes: "n".repeat(900_000) })] }),
    "one character made of very many": plan({ planDays: [bad, day("Legs", { notes: "a" + "\u0301".repeat(450_000) })] }),
    "a huge list of days": plan({ planDays: Array(5000).fill(bad) }),
    "a huge library": plan({ exercises: Array(200_000).fill(0) }),
    "a huge removeDays": plan({ removeDays: Array(150_000).fill("") }),
    "huge form cues": plan({ exercises: [exercise("", { formCues: Array(150_000).fill("") })] }),
    "huge muscles": plan({ exercises: [exercise("", { primaryMuscles: Array(150_000).fill("") })] }),
  };
  for (const [label, args] of Object.entries(oversized)) {
    assert.match(await refused(env, args), /^plan: .*200 KB/, label);
  }
  assert.deepEqual(await storedPlans(env), []);
});

test("too many days are refused before any day is checked", async () => {
  const error = await refused(makeEnv(), plan({ planDays: Array(15).fill(day("")) }));
  assert.ok(error.startsWith("planDays: "), error);
});

test("a long text is counted only until it is known to be too long", async (t) => {
  const segment = Intl.Segmenter.prototype.segment;
  let counted = 0;
  t.mock.method(Intl.Segmenter.prototype, "segment", function (text) {
    const segments = segment.call(this, text);
    return {
      *[Symbol.iterator]() {
        for (const part of segments) {
          counted++;
          yield part;
        }
      },
    };
  });
  const error = await refused(makeEnv(), plan({ planDays: [day("Pull", { notes: "n".repeat(300_000) })] }));
  assert.ok(error.startsWith("planDays[0].notes: "), error);
  assert.equal(counted, 1001);
});

test("a full plan near 200 KB is accepted, also with unknown keys on top", async () => {
  const cues = (i) => exercise(`Extra ${i}`, { formCues: ["t".repeat(1000)] });
  const full = plan({ exercises: [exercise(), ...Array.from({ length: 170 }, (_, i) => cues(i))] });
  const env = makeEnv();
  await sent(env, { ...full, comment: "c".repeat(150_000) });
  const [waiting] = await waitingPlans(env);
  assert.ok(waiting.json.length > 190_000 && waiting.json.length <= 200_000, String(waiting.json.length));
});

test("an exercise nobody has heard of is refused", async () => {
  const env = makeEnv();
  const unknown = { version: 1, exercises: [], planDays: [day("Pull", { exercises: [row("Made-up Press")] })] };
  const error = await refused(env, unknown);
  assert.ok(error.startsWith("planDays[0].exercises[0].exercise: "), error);
  assert.match(error, /Made-up Press.*list it in "exercises"/i);
  assert.deepEqual(await storedPlans(env), []);
});

test("a known exercise may be written with other capitals and spaces", async () => {
  const usesIt = { version: 1, exercises: [], planDays: [day("Pull", { exercises: [row(" lat PULLDOWN ")] })] };

  const listed = makeEnv();
  await sent(listed, { ...usesIt, exercises: [exercise()] });

  const synced = makeEnv();
  await upload(synced, { documents: { plan: JSON.stringify({ version: 1, exercises: [exercise()], planDays: [] }) } });
  await sent(synced, usesIt);

  const waiting = makeEnv();
  await sent(waiting, plan());
  await sent(waiting, usesIt);
  // Once that plan is no longer waiting and the phone hasn't synced it, the name is unknown again.
  await waiting.DB.prepare("UPDATE plans SET status = 'rejected'").run();
  await refused(waiting, { ...usesIt, planDays: [{ ...usesIt.planDays[0], sortOrder: 2 }] });
});

test("a name matches however its accents are encoded", async () => {
  const composed = "Élévation".normalize("NFC");
  const split = composed.normalize("NFD");
  assert.notEqual(composed, split);
  for (const [listed, used] of [[composed, split], [split, composed]]) {
    const env = makeEnv();
    await sent(env, plan({ exercises: [exercise(listed)], planDays: [day("Pull", { exercises: [row(used)] })] }));
    const twice = await refused(env, plan({ planDays: [day(listed), day(used)] }));
    assert.ok(twice.startsWith("planDays[1].name: "), twice);

    await upload(env, { workouts: [{ ...onDay(1), json: JSON.stringify({ date: "2026-01-01", sets: [{ exercise: listed }] }) }] });
    const { workouts } = await read(env, "get_workouts", { exercise: used });
    assert.deepEqual(workouts.map((w) => w.sets), [[{ exercise: listed }]]);
  }
});

test("the same plan sent again within 10 minutes counts once", async () => {
  for (const status of ["waiting", "applied", "unchanged"]) {
    const env = makeEnv();
    const first = await sent(env);
    await env.DB.prepare("UPDATE plans SET status = ?").bind(status).run();
    env.now = () => NOW + TEN_MINUTES;
    // Other key order, extra spaces and unknown keys don't make it a different plan.
    const { version, exercises, planDays } = plan();
    const again = await sent(env, { note: "x", planDays: [{ ...planDays[0], name: " Pull " }], exercises, version });
    assert.equal(again.receipt, first.receipt, status);
    assert.equal((await storedPlans(env)).length, 1, status);
  }
});

test("a repeat counts as new after an undo, a rejection or 10 minutes", async () => {
  for (const [status, later] of [["undone", 0], ["rejected", 0], ["waiting", TEN_MINUTES + 1]]) {
    const env = makeEnv();
    const first = await sent(env);
    await env.DB.prepare("UPDATE plans SET status = ?").bind(status).run();
    env.now = () => NOW + later;
    assert.notEqual((await sent(env)).receipt, first.receipt, status);
    assert.equal((await storedPlans(env)).length, 2, status);
  }
});

test("only a repeat of the newest plan counts once", async () => {
  const env = makeEnv();
  const pull = await sent(env);
  await sent(env, plan({ planDays: [day("Legs")] }));
  assert.notEqual((await sent(env)).receipt, pull.receipt);
  assert.equal((await storedPlans(env)).length, 3);
});

test("with 20 plans waiting another is refused, but a repeat still answers", async () => {
  const env = makeEnv();
  let last;
  for (let i = 0; i < 20; i++) {
    env.now = () => NOW + i;
    last = await sent(env, plan({ planDays: [day(`Day ${i}`)] }));
  }
  const error = await refused(env, plan());
  assert.match(error, /20 plans are already waiting/);
  assert.equal((await storedPlans(env)).length, 20);
  assert.equal((await sent(env, plan({ planDays: [day("Day 19")] }))).receipt, last.receipt);
});

// The phone gets all waiting plans in one answer, which has to stay small enough for 10 ms of computing.
test("waiting plans take up 500 KB at most, and a repeat still answers", async () => {
  const env = makeEnv();
  // Three bytes a letter, so counting letters instead of bytes would let too much in.
  const cues = Array.from({ length: 65 }, () => "ก".repeat(1000));
  const big = (name) => plan({ exercises: [exercise("Lat Pulldown", { formCues: cues })], planDays: [day(name)] });
  await sent(env, big("Pull"));
  const second = await sent(env, big("Legs"));

  const error = await refused(env, big("Upper"));
  assert.match(error, /^plan: .*already waiting.*the phone must fetch them first.*open the app, then send again/i);
  assert.equal((await storedPlans(env)).length, 2);
  assert.equal((await sent(env, big("Legs"))).receipt, second.receipt);
  await sent(env, plan({ planDays: [day("Small")] })); // there is still room for a small one

  // Only waiting plans count.
  await env.DB.prepare("UPDATE plans SET status = 'applied'").run();
  await sent(env, big("Upper"));
});

test("waiting plans may fill the 500 KB exactly", async () => {
  for (const [size, fits] of [[1, true], [2, false]]) {
    const env = makeEnv();
    const next = plan({ planDays: [day("Legs")] });
    const probe = makeEnv();
    await sent(probe, next);
    const [{ bytes }] = await rows(probe, "SELECT length(CAST(json AS BLOB)) AS bytes FROM plans");
    await addPlan(env, "filler");
    await env.DB.prepare("UPDATE plans SET json = ?").bind("x".repeat(500_000 - bytes - 1 + size)).run();
    if (fits) await sent(env, next);
    else assert.match(await refused(env, next), /already waiting/);
  }
});

test("only 20 plans are kept, and a waiting one is never dropped", async () => {
  const env = makeEnv();
  await addPlan(env, "old-waiting", { receivedAt: "2026-01-01T08:00:00.000Z" });
  for (let i = 10; i < 29; i++) {
    await addPlan(env, `done${i}`, { receivedAt: `2026-01-02T08:${i}:00.000Z`, status: "applied" });
  }
  const { receipt } = await sent(env);

  const kept = (await storedPlans(env)).map((p) => p.receipt);
  assert.equal(kept.length, 20);
  assert.ok(kept.includes("old-waiting"));
  assert.ok(kept.includes(receipt));
  assert.ok(!kept.includes("done10"));
  assert.ok(kept.includes("done11"));
});

// ---- get_workouts for one exercise ----

const set = (name, setIndex = 1) => ({ exercise: name, setIndex, weightKg: 10, reps: 12 });
const note = (name) => ({ exercise: name, text: `Made-up note on ${name}` });

// A made-up workout on the given day with these sets (and whatever else).
function holding(number, sets, extra = {}) {
  const workout = onDay(number);
  return { ...workout, json: JSON.stringify({ ...JSON.parse(workout.json), sets, ...extra }) };
}

const daysOf = (workouts) => workouts.map((w) => Number(w.date.slice(-2)));

test("get_workouts with an exercise: only its workouts, sets and notes", async () => {
  const env = makeEnv();
  const extra = { planDay: "Pull", durationMin: 50, source: "app", notes: "Made-up session note" };
  await upload(env, {
    workouts: [
      holding(1, [set("Bicep Curl", 1), set("Lat Pulldown"), set("Bicep Curl", 2)], {
        ...extra,
        exerciseNotes: [note("Lat Pulldown"), note("Bicep Curl")],
      }),
      holding(2, [set("Lat Pulldown")]),
      holding(3, [set("Bicep Curl")], { exerciseNotes: [note("Lat Pulldown")] }),
      holding(4, [], { exerciseNotes: [note("Bicep Curl")] }), // a note alone is not enough
    ],
  });

  const reply = await read(env, "get_workouts", { exercise: "Bicep Curl" });
  assert.deepEqual(Object.keys(reply), ["lastSyncedAt", "version", "workouts", "hasOlder"]);
  assert.deepEqual(reply.workouts, [
    { date: "2026-01-03", title: "Made-up 3", sets: [set("Bicep Curl")] },
    {
      date: "2026-01-01",
      title: "Made-up 1",
      sets: [set("Bicep Curl", 1), set("Bicep Curl", 2)],
      ...extra,
      exerciseNotes: [note("Bicep Curl")],
    },
  ]);
});

test("get_workouts with an exercise: capitals and outer spaces don't matter, in any language", async () => {
  const env = makeEnv();
  await upload(env, {
    workouts: [
      holding(1, [set("  ÉLÉVATION Latérale ")], { exerciseNotes: [note("Élévation LATÉRALE")] }),
      holding(2, [set("élévation latérale"), set("Élévation")]),
      holding(3, [set("\tBicep CURL\n")]),
    ],
  });

  const raises = await read(env, "get_workouts", { exercise: " Élévation latérale  " });
  assert.deepEqual(daysOf(raises.workouts), [2, 1]);
  assert.deepEqual(raises.workouts[0].sets, [set("élévation latérale")]);
  // Names are passed on as the user typed them.
  assert.deepEqual(raises.workouts[1].sets, [set("  ÉLÉVATION Latérale ")]);
  assert.deepEqual(raises.workouts[1].exerciseNotes, [note("Élévation LATÉRALE")]);

  assert.deepEqual(daysOf((await read(env, "get_workouts", { exercise: "bicep curl" })).workouts), [3]);
});

test("get_workouts with an exercise: limit, hasOlder, from and to count matching workouts only", async () => {
  const env = makeEnv();
  // Curls on the odd days of 1 to 25 January, something else in between.
  const all = Array.from({ length: 25 }, (_, i) => holding(i + 1, [set(i % 2 ? "Lat Pulldown" : "Bicep Curl")]));
  await upload(env, { workouts: all });
  const curls = async (args) => {
    const { workouts, hasOlder } = await read(env, "get_workouts", { exercise: "Bicep Curl", ...args });
    return { days: daysOf(workouts), hasOlder };
  };

  assert.deepEqual(await curls({}), { days: [25, 23, 21, 19, 17, 15, 13, 11, 9, 7], hasOlder: true });
  assert.deepEqual(await curls({ limit: 2 }), { days: [25, 23], hasOlder: true });
  assert.equal((await curls({ limit: 13 })).hasOlder, false);
  assert.deepEqual(await curls({ from: "2026-01-04", to: "2026-01-09" }), { days: [9, 7, 5], hasOlder: false });
  assert.deepEqual(await curls({ to: "2026-01-06", limit: 2 }), { days: [5, 3], hasOlder: true });
  assert.deepEqual(await curls({ from: "2026-01-02", limit: 12 }), {
    days: [25, 23, 21, 19, 17, 15, 13, 11, 9, 7, 5, 3],
    hasOlder: false,
  });
});

test("get_workouts with an exercise nobody did gives an empty list", async () => {
  const empty = { lastSyncedAt: null, version: 1, workouts: [], hasOlder: false };
  assert.deepEqual(await read(makeEnv(), "get_workouts", { exercise: "Bicep Curl" }), empty);
  const env = makeEnv();
  await upload(env, { workouts: [holding(1, [set("Lat Pulldown")])] });
  for (const exercise of ["Bicep Curl", "Lat", `"Lat Pulldown"`, "%"]) {
    assert.deepEqual(await read(env, "get_workouts", { exercise }), empty, exercise);
  }
});

test("get_workouts: a bad exercise names the field", async () => {
  const env = makeEnv();
  for (const exercise of ["", "   ", "n".repeat(101), 7, true, ["Bicep Curl"], {}]) {
    const reply = await tool(env, "get_workouts", { exercise });
    assert.equal(reply.isError, true, JSON.stringify(exercise));
    assert.ok(reply.value.error.startsWith("exercise:"), reply.value.error);
  }
  await read(env, "get_workouts", { exercise: ` ${"🇮🇳".repeat(100)} ` });
});

test("get_workouts with an exercise: stored rows of the wrong shape break nothing", async () => {
  const env = makeEnv();
  const stored = (number, json) => ({ ...onDay(number), json });
  const curl = set("Bicep Curl");
  await upload(env, {
    workouts: [
      stored(1, "{broken"),
      stored(2, "null"),
      stored(3, `"Bicep Curl"`),
      stored(4, `{"date":"2026-01-04"}`),
      stored(5, `{"date":"2026-01-05","sets":"Bicep Curl"}`),
      stored(6, `{"date":"2026-01-06","sets":7}`),
      stored(7, JSON.stringify({ date: "2026-01-07", sets: { first: curl } })),
      stored(8, JSON.stringify({ date: "2026-01-08", sets: [null, 1, "Bicep Curl", [curl], {}, set(5)] })),
      stored(9, JSON.stringify({
        date: "2026-01-09",
        sets: [null, "{broken", set(5), curl],
        exerciseNotes: "not a list",
      })),
      stored(10, JSON.stringify({ date: "2026-01-10", sets: [curl], exerciseNotes: [null, 3, {}] })),
    ],
  });

  const { workouts, hasOlder } = await read(env, "get_workouts", { exercise: "Bicep Curl" });
  assert.deepEqual(workouts, [
    { date: "2026-01-10", sets: [curl] },
    { date: "2026-01-09", sets: [curl] },
  ]);
  assert.equal(hasOlder, false);
});

test("get_workouts with an exercise: other workouts are not read into the Worker", async () => {
  const env = makeEnv();
  await upload(env, {
    workouts: [holding(1, [set("Bicep Curl")]), holding(2, [set("Lat Pulldown")])],
  });
  // Note down everything the database hands back.
  const handedBack = [];
  const prepare = env.DB.prepare;
  const watched = (statement) => ({
    ...statement,
    bind: (...values) => watched(statement.bind(...values)),
    all: async () => {
      const reply = await statement.all();
      handedBack.push(...reply.results);
      return reply;
    },
  });
  env.DB.prepare = (sql) => watched(prepare(sql));

  await read(env, "get_workouts", { exercise: "Bicep Curl" });
  const text = JSON.stringify(handedBack);
  assert.match(text, /Made-up 1/);
  assert.doesNotMatch(text, /Made-up 2/);
});

test("tools/list offers exercise for progress on one exercise", async () => {
  const [getWorkouts] = (await mcp(makeEnv(), rpc("tools/list"))).body.result.tools;
  assert.equal(getWorkouts.inputSchema.properties.exercise.type, "string");
  assert.match(getWorkouts.description, /progress on one exercise/);
  assert.match(getWorkouts.description, /get_plan/);
});
