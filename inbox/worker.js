// The inbox between the iPhone and Muse: one Cloudflare Worker and one D1 database.
// The phone holds the master copy; the inbox mirrors it.
//
// This stays a single file with no imports, so it can be pasted into Cloudflare's
// web editor. It needs a D1 database bound as DB, and two different Secrets of at
// least 32 characters: APP_KEY (the iPhone) and MUSE_KEY (Muse).

// Who may use Muse's door, /mcp. Another AI app is one more line here and one more Secret.
const READERS = [{ name: "Muse", secret: "MUSE_KEY" }];

const MIN_KEY_LENGTH = 32;
const MAX_BODY_BYTES = 1_000_000;
const MAX_WORKOUTS_PER_REQUEST = 25; // the free plan allows 50 database queries per request
const DOCUMENT_NAMES = ["plan", "body"];
const PLAN_RESULTS = ["applied", "unchanged", "rejected", "undone"];

// MCP changed in July 2026. "Modern" requests carry their version in _meta;
// "legacy" ones (Muse) start with an "initialize" call. This answers both.
const MODERN = "2026-07-28";
const LEGACY = ["2025-11-25", "2025-06-18", "2025-03-26"];
const SERVER_INFO = { name: "workout-inbox", version: "1.0.0" };
const INSTRUCTIONS =
  "The user's workout app. Weights are in kg; weightKg null means bodyweight. " +
  "Left and right rows with the same setIndex are one set. Read get_plan before send_plan. " +
  "lastSyncedAt is when the phone last sent its data, so say how old it is.";

// What a plan from Muse may contain. The app checks the same limits.
const MAX_PLAN_BYTES = 200_000;
// What was sent may be bigger than the tidy copy (extra spaces, unknown keys), but not
// endlessly: beyond this it is refused unread, to stay within the 10 ms of computing.
const MAX_SENT_PLAN_LENGTH = 2 * MAX_PLAN_BYTES;
const MAX_DAYS = 14;
const MAX_EXERCISES_PER_DAY = 30;
const MAX_NAME_LENGTH = 100;
const MAX_TEXT_LENGTH = 1000;
const MAX_SETS = 20;
const MAX_REPS = 200;
const MAX_REST_SECONDS = 1800;

const MAX_WAITING_PLANS = 20; // also how many plans are kept
// /app/sync sends all waiting plans in one answer. More than this could take over 10 ms of
// computing: Cloudflare would stop every sync, and the phone could never fetch them.
const MAX_WAITING_BYTES = 500_000;
const REPEAT_WINDOW_MS = 10 * 60_000;

const APP_ROUTES = {
  "/app/sync": sync,
  "/app/items": storeItems,
  "/app/plans/result": storePlanResult,
};

const TABLES = [
  `CREATE TABLE IF NOT EXISTS workouts
     (id TEXT PRIMARY KEY, started_at INTEGER NOT NULL, fingerprint TEXT NOT NULL, json TEXT NOT NULL)`,
  `CREATE TABLE IF NOT EXISTS documents
     (name TEXT PRIMARY KEY, fingerprint TEXT NOT NULL, json TEXT NOT NULL)`,
  `CREATE TABLE IF NOT EXISTS plans
     (receipt TEXT PRIMARY KEY, received_at TEXT NOT NULL, content_hash TEXT NOT NULL,
      json TEXT NOT NULL, status TEXT NOT NULL, detail TEXT NOT NULL)`,
  `CREATE TABLE IF NOT EXISTS state (key TEXT PRIMARY KEY, value TEXT NOT NULL)`,
];

// The checklist is compared inside the database, which costs the Worker almost no
// computing time. Each "?" is the phone's list as one piece of JSON text.
const NEEDED_WORKOUTS = `
  SELECT c.value->>'id' AS id FROM json_each(?) c
  LEFT JOIN workouts w ON w.id = c.value->>'id'
  WHERE w.fingerprint IS NULL OR w.fingerprint <> c.value->>'fingerprint'`;
const NEEDED_DOCUMENTS = `
  SELECT c.key AS name FROM json_each(?) c
  LEFT JOIN documents d ON d.name = c.key
  WHERE d.fingerprint IS NULL OR d.fingerprint <> c.value`;

// Each entry of every workout's "sets", as rows "s", and the exercise it names (if any).
// CASE keeps stored text that isn't JSON, and entries that aren't objects, from breaking the query.
const EACH_SET = "json_each(CASE WHEN json_valid(workouts.json) THEN workouts.json ELSE '{}' END, '$.sets') s";
const SET_EXERCISE = "CASE WHEN s.type = 'object' THEN s.value->>'exercise' END";

export default {
  async fetch(request, env) {
    const { pathname, origin } = new URL(request.url);
    const seen = {}; // more for the log line: the tool and the client's name
    let response;
    try {
      response = await answer(request, env, pathname, origin, seen);
    } catch {
      // The error's own text could quote what was sent, so it goes nowhere.
      response = json({ error: "Something went wrong in the inbox." }, 500);
    }
    // Shows up in Cloudflare under Observability. Never log keys or anything that
    // was sent: an unknown path could contain either, so only known ones are named.
    const path = Object.hasOwn(APP_ROUTES, pathname) || pathname === "/mcp" ? pathname : "other";
    console.log(JSON.stringify({ httpMethod: request.method, path, status: response.status, ...seen }));
    return response;
  },
};

async function answer(request, env, pathname, origin, seen) {
  const problem = setupProblem(env);
  if (problem) return json({ error: `Setup not finished: ${problem}` }, 500);

  const sentOrigin = request.headers.get("Origin");
  if (sentOrigin && sentOrigin !== origin) return json({ error: "Origin not allowed." }, 403);

  // Each door accepts only its own key. Elsewhere either key gets a plain "Not found".
  const isAppDoor = pathname.startsWith("/app/");
  const isMcpDoor = pathname === "/mcp";
  const readerKeys = READERS.map((reader) => env[reader.secret]);
  let keys = [env.APP_KEY, ...readerKeys];
  if (isAppDoor) keys = [env.APP_KEY];
  if (isMcpDoor) keys = readerKeys;
  if (!(await hasOneOf(request, keys))) {
    const body = { error: "The inbox is working, but this request has no valid key." };
    return json(body, 401, { "WWW-Authenticate": "Bearer" });
  }

  const route = isAppDoor && Object.hasOwn(APP_ROUTES, pathname) ? APP_ROUTES[pathname] : null;
  if (!route && !isMcpDoor) return json({ error: "Not found." }, 404);
  if (request.method !== "POST") return json({ error: "Use POST." }, 405, { Allow: "POST" });

  const bytes = await request.arrayBuffer();
  if (bytes.byteLength > MAX_BODY_BYTES) {
    if (isMcpDoor) return failure(null, -32600, "Request is too large.", 413);
    return json({ error: "Request is too large." }, 413);
  }
  if (isMcpDoor) return answerMcp(request, env, bytes, seen);
  let body;
  try {
    body = JSON.parse(new TextDecoder().decode(bytes));
  } catch {
    return json({ error: "Not valid JSON." }, 400);
  }
  if (!isObject(body)) return json({ error: "Expected a JSON object." }, 400);

  await ensureTables(env.DB);
  return route(body, env);
}

// POST /app/sync: the phone lists what it has; the inbox says what it is missing.
async function sync({ workouts, documents }, env) {
  // Check everything first: a list that is cut short or garbled must never delete.
  const wellFormed =
    Array.isArray(workouts) &&
    workouts.every((item) => isText(item?.id) && isText(item?.fingerprint)) &&
    isObject(documents) &&
    Object.entries(documents).every(([name, print]) => DOCUMENT_NAMES.includes(name) && isText(print));
  if (!wellFormed) return json({ error: "The checklist is incomplete." }, 400);

  const workoutList = JSON.stringify(workouts);
  const documentList = JSON.stringify(documents);
  const now = new Date(env.now?.() ?? Date.now()).toISOString();

  const [, neededWorkouts, neededDocuments, plans] = await env.DB.batch([
    // Workouts that are no longer on the phone are removed here too.
    env.DB.prepare("DELETE FROM workouts WHERE id NOT IN (SELECT value->>'id' FROM json_each(?))")
      .bind(workoutList),
    env.DB.prepare(NEEDED_WORKOUTS).bind(workoutList),
    env.DB.prepare(NEEDED_DOCUMENTS).bind(documentList),
    env.DB.prepare(`SELECT receipt, received_at AS receivedAt, json FROM plans
                    WHERE status = 'waiting' ORDER BY received_at, rowid`),
    // Remember the time only when the inbox is completely up to date.
    env.DB.prepare(`INSERT INTO state (key, value) SELECT 'last_synced_at', ?
                    WHERE NOT EXISTS (${NEEDED_WORKOUTS}) AND NOT EXISTS (${NEEDED_DOCUMENTS})
                    ON CONFLICT (key) DO UPDATE SET value = excluded.value`)
      .bind(now, workoutList, documentList),
  ]);

  return json({
    needWorkouts: neededWorkouts.results.map((row) => row.id),
    needDocuments: neededDocuments.results.map((row) => row.name),
    plans: plans.results,
  });
}

// POST /app/items: the phone sends what was asked for. Sending it twice is harmless.
async function storeItems({ workouts, documents }, env) {
  if (!Array.isArray(workouts) || !Array.isArray(documents)) {
    return json({ error: "workouts and documents must be lists." }, 400);
  }
  if (workouts.length > MAX_WORKOUTS_PER_REQUEST) {
    return json({ error: "Too many workouts in one request." }, 413);
  }
  const hasContent = (item) => isText(item?.fingerprint) && isText(item?.json);
  const wellFormed =
    workouts.every((item) => hasContent(item) && isText(item.id) && Number.isInteger(item.startedAt)) &&
    documents.every((item) => hasContent(item) && DOCUMENT_NAMES.includes(item.name)) &&
    new Set(documents.map((item) => item.name)).size === documents.length; // each name once
  if (!wellFormed) return json({ error: "An item is incomplete." }, 400);

  const writes = [
    ...workouts.map((item) =>
      env.DB.prepare("INSERT OR REPLACE INTO workouts (id, started_at, fingerprint, json) VALUES (?, ?, ?, ?)")
        .bind(item.id, item.startedAt, item.fingerprint, item.json)),
    ...documents.map((item) =>
      env.DB.prepare("INSERT OR REPLACE INTO documents (name, fingerprint, json) VALUES (?, ?, ?)")
        .bind(item.name, item.fingerprint, item.json)),
  ];
  if (writes.length > 0) await env.DB.batch(writes);
  return json({ stored: writes.length });
}

// POST /app/plans/result: the phone reports what happened to a plan from Muse.
async function storePlanResult({ receipt, status, detail }, env) {
  if (!isText(receipt) || !PLAN_RESULTS.includes(status) || typeof detail !== "string") {
    return json({ error: "Expected receipt, status and detail." }, 400);
  }
  const { meta } = await env.DB.prepare("UPDATE plans SET status = ?, detail = ? WHERE receipt = ?")
    .bind(status, detail, receipt)
    .run();
  if (meta.changes === 0) return json({ error: "Unknown receipt." }, 404);
  return json({ ok: true });
}

// ---- Muse's door: /mcp ----
// Muse may read everything and drop off a plan, nothing else.

async function answerMcp(request, env, bytes, seen) {
  let message;
  try {
    message = JSON.parse(new TextDecoder().decode(bytes));
  } catch {
    return failure(null, -32700, "Not valid JSON.", 400);
  }
  if (message?.jsonrpc !== "2.0" || typeof message.method !== "string") {
    return failure(null, -32600, "Not a JSON-RPC request.", 400);
  }

  const meta = message.params?._meta;
  const client =
    message.params?.clientInfo?.name ??
    meta?.["io.modelcontextprotocol/clientInfo"]?.name ??
    request.headers.get("User-Agent");
  // The client chose this text, so only a short, plain version of it is logged.
  if (typeof client === "string") seen.client = client.replace(/[^\w ./-]/g, "").slice(0, 40);

  if (message.id === undefined) return new Response(null, { status: 202 });

  const call = { env, seen };
  const bodyVersion = meta?.["io.modelcontextprotocol/protocolVersion"];
  return bodyVersion
    ? answerModern(request, message, bodyVersion, call)
    : answerLegacy(request, message, call);
}

function answerModern(request, { id, method, params }, version, call) {
  const mismatch =
    request.headers.get("MCP-Protocol-Version") !== version ||
    request.headers.get("Mcp-Method") !== method ||
    (method === "tools/call" && request.headers.get("Mcp-Name") !== params.name);
  if (mismatch) return failure(id, -32020, "Headers do not match the request body.", 400);
  if (version !== MODERN) {
    const data = { supported: [MODERN, ...LEGACY], requested: version };
    return failure(id, -32022, "Unsupported protocol version", 400, data);
  }

  const done = (result) => success(id, {
    resultType: "complete",
    ...result,
    _meta: { "io.modelcontextprotocol/serverInfo": SERVER_INFO },
  });
  const cache = { ttlMs: 0, cacheScope: "private" };
  if (method === "server/discover") {
    return done({
      supportedVersions: [MODERN, ...LEGACY],
      capabilities: { tools: {} },
      instructions: INSTRUCTIONS,
      ...cache,
    });
  }
  if (method === "tools/list") return done({ tools: toolList(), ...cache });
  if (method === "tools/call") return callTool(id, params, done, call);
  return failure(id, -32601, "Method not found", 404);
}

function answerLegacy(request, { id, method, params }, call) {
  const done = (result) => success(id, result);
  if (method === "initialize") {
    const asked = params?.protocolVersion;
    return done({
      protocolVersion: LEGACY.includes(asked) ? asked : LEGACY[0],
      capabilities: { tools: {} },
      serverInfo: SERVER_INFO,
      instructions: INSTRUCTIONS,
    });
  }
  const header = request.headers.get("MCP-Protocol-Version");
  if (header && !LEGACY.includes(header)) return failure(id, -32602, "Missing version in _meta.", 400);
  if (method === "ping") return done({});
  if (method === "tools/list") return done({ tools: toolList() });
  if (method === "tools/call") return callTool(id, params, done, call);
  return failure(id, -32601, "Method not found", 200);
}

// ---- The tools ----

const TOOLS = {
  get_workouts: {
    run: getWorkouts,
    readOnly: true,
    title: "Get workouts",
    description:
      "The user's finished workouts, newest first, set by set. Weights are in kg; weightKg null means " +
      "bodyweight. Left and right rows with the same setIndex are one set. An exercise note may be the " +
      "plan's instruction rather than something the user wrote; the sets show what was really done. " +
      "hasOlder says whether older workouts also match. For progress on one exercise, pass exercise " +
      "with its name as in get_plan.",
    properties: {
      limit: { type: "integer", minimum: 1, maximum: 50, description: "How many workouts. Default 10." },
      from: { type: "string", description: "First date to include, yyyy-MM-dd." },
      to: { type: "string", description: "Last date to include, yyyy-MM-dd." },
      exercise: {
        type: "string",
        description: "Only workouts with this exercise, showing only its sets and notes.",
      },
    },
  },
  get_plan: {
    run: getPlan,
    readOnly: true,
    title: "Get the current plan",
    description:
      "The user's current plan, with the whole exercise library in `exercises`, and what happened to " +
      "the last plans you sent. Weights are in kg. Read this before send_plan. A plan that only suggests " +
      "removing days stays `waiting` until the user has answered, so don't send it again.",
    properties: {},
  },
  get_body_measurements: {
    run: getBodyMeasurements,
    readOnly: true,
    title: "Get body measurements",
    description: "The user's body weight (kg) and waist (cm) entries, newest first.",
    properties: {},
  },
  send_plan: {
    run: sendPlan,
    readOnly: false,
    title: "Send a plan",
    description:
      "Drops off a workout plan. The app applies it when the user next opens the app. Read get_plan " +
      "first. Each day you send replaces that whole day, so send all of its exercises; days you leave " +
      "out stay as they are. Reuse exercise names from the library and list new ones in `exercises` " +
      "(it may be empty). removeDays only asks the user whether to remove those days. Weights are in kg. " +
      `Limits: 1 to ${MAX_DAYS} days (none if removeDays names one), 1 to ${MAX_EXERCISES_PER_DAY} exercises a day, ` +
      `names up to ${MAX_NAME_LENGTH} characters, notes and form cues up to ${MAX_TEXT_LENGTH}, ` +
      `sets 1 to ${MAX_SETS}, reps 1 to ${MAX_REPS}, rest 0 to ${MAX_REST_SECONDS} seconds, ` +
      `${MAX_PLAN_BYTES / 1000} KB in all.`,
    properties: {
      version: { type: "integer", const: 1 },
      exercises: {
        type: "array",
        description: "New or changed library exercises.",
        items: {
          type: "object",
          properties: {
            name: { type: "string" },
            primaryMuscles: { type: "array", items: { type: "string" } },
            equipment: { type: "string" },
            isUnilateral: { type: "boolean", description: "Done one side at a time." },
            defaultRestSeconds: { type: "integer" },
            formCues: { type: "array", items: { type: "string" } },
          },
          required: ["name", "primaryMuscles", "equipment", "isUnilateral", "defaultRestSeconds", "formCues"],
        },
      },
      planDays: {
        type: "array",
        items: {
          type: "object",
          properties: {
            name: { type: "string" },
            sortOrder: { type: "integer", description: "The day's position in the plan." },
            notes: { type: ["string", "null"] },
            exercises: {
              type: "array",
              items: {
                type: "object",
                properties: {
                  exercise: { type: "string", description: "The exercise's name." },
                  targetSets: { type: "integer" },
                  repRangeLow: { type: ["integer", "null"], description: "null for cardio." },
                  repRangeHigh: { type: ["integer", "null"] },
                  restSeconds: { type: "integer" },
                  notes: { type: "string" },
                  supersetGroup: { type: ["integer", "null"] },
                },
                required: ["exercise", "targetSets", "restSeconds"],
              },
            },
          },
          required: ["name", "sortOrder", "exercises"],
        },
      },
      removeDays: { type: "array", items: { type: "string" }, description: "Names of days to suggest removing." },
    },
    required: ["version", "exercises", "planDays"],
  },
};

function toolList() {
  return Object.entries(TOOLS).map(([name, { title, description, properties, required, readOnly }]) => ({
    name,
    title,
    description,
    inputSchema: { type: "object", properties, ...(required && { required }) },
    annotations: { readOnlyHint: readOnly, ...(!readOnly && { destructiveHint: false }) },
  }));
}

async function callTool(id, params, done, { env, seen }) {
  const name = params?.name;
  if (!Object.hasOwn(TOOLS, name)) return failure(id, -32602, "Unknown tool", 200);
  seen.tool = name;
  const args = params.arguments ?? {};
  if (!isObject(args)) return failure(id, -32602, "arguments must be an object.", 200);

  const reply = (value, isError = false) =>
    done({ content: [{ type: "text", text: JSON.stringify(value) }], isError });
  await ensureTables(env.DB);
  try {
    return reply(await TOOLS[name].run(args, env));
  } catch (error) {
    // Something wrong with the input: tell Muse, so it can fix it and try again.
    if (error instanceof BadInput) return reply({ error: error.message }, true);
    throw error;
  }
}

async function getWorkouts({ limit, from, to, exercise }, env) {
  const count = integer(limit ?? 10, "limit", 1, 50);
  const first = from == null ? "" : date(from, "from");
  const last = to == null ? "9999-99-99" : date(to, "to");
  const wanted = exercise == null ? null : nameKey(cleanName(exercise, "exercise"));
  const values = [first, last];
  let hasExercise = "";
  if (wanted !== null) {
    hasExercise = `AND json_type(json, '$.sets') = 'array'
      AND EXISTS (SELECT 1 FROM ${EACH_SET}
                  WHERE ${SET_EXERCISE} IN (SELECT value FROM json_each(?)))`;
    values.push(JSON.stringify(await spellingsOf(wanted, env)));
  }
  // One more than asked for shows whether there are older ones. Rows that aren't JSON are left out.
  const { results } = await env.DB.prepare(
    `SELECT json FROM workouts
     WHERE CASE WHEN json_valid(json) THEN ifnull(json->>'date', '') BETWEEN ? AND ? ${hasExercise} END
     ORDER BY started_at DESC LIMIT ?`)
    .bind(...values, count + 1)
    .all();
  const workouts = results.slice(0, count).map((row) => JSON.parse(row.json));
  return {
    lastSyncedAt: await lastSyncedAt(env),
    version: 1,
    workouts: wanted === null ? workouts : workouts.map((workout) => onlyExercise(workout, wanted)),
    hasOlder: results.length > count,
  };
}

// The stored ways of writing an exercise's name. SQLite's lower() and trim() only know English
// letters and plain spaces, so the names are compared here, as everywhere else.
async function spellingsOf(wanted, env) {
  const { results } = await env.DB.prepare(
    `SELECT DISTINCT ${SET_EXERCISE} AS name FROM workouts, ${EACH_SET}`).all();
  return results.map((row) => row.name).filter((name) => isName(name, wanted));
}

// The workout with only that exercise's sets and notes.
function onlyExercise(workout, wanted) {
  const isWanted = (item) => isName(item?.exercise, wanted);
  workout.sets = workout.sets.filter(isWanted);
  const notes = Array.isArray(workout.exerciseNotes) ? workout.exerciseNotes.filter(isWanted) : [];
  // As the app does, leave the list out when it is empty.
  if (notes.length > 0) workout.exerciseNotes = notes;
  else delete workout.exerciseNotes;
  return workout;
}

async function getPlan(_args, env) {
  const { results } = await env.DB.prepare(
    `SELECT receipt, received_at AS receivedAt, status, detail FROM plans
     ORDER BY received_at DESC, rowid DESC LIMIT 5`).all();
  return {
    lastSyncedAt: await lastSyncedAt(env),
    plan: await storedDocument(env, "plan"),
    plansYouSent: results,
  };
}

async function getBodyMeasurements(_args, env) {
  return {
    lastSyncedAt: await lastSyncedAt(env),
    measurements: (await storedDocument(env, "body")) ?? [],
  };
}

async function sendPlan(args, env) {
  if (JSON.stringify(args).length > MAX_SENT_PLAN_LENGTH) refuseTooLarge();
  const plan = cleanPlan(args);
  const text = JSON.stringify(plan);
  const size = new TextEncoder().encode(text).length;
  if (size > MAX_PLAN_BYTES) refuseTooLarge();
  const now = env.now?.() ?? Date.now();
  const contentHash = hex(await sha256(text));
  const note =
    "The plan is used when the user next opens the app." +
    (plan.removeDays.length > 0 ? " The user is asked before any day in removeDays is removed." : "");

  // The same plan again, shortly after, is a retry: answer as before and store nothing.
  const newest = await env.DB.prepare(
    `SELECT receipt, received_at AS receivedAt, content_hash AS contentHash, status FROM plans
     ORDER BY received_at DESC, rowid DESC LIMIT 1`).first();
  const isRepeat =
    newest?.contentHash === contentHash &&
    now - Date.parse(newest.receivedAt) <= REPEAT_WINDOW_MS &&
    ["waiting", "applied", "unchanged"].includes(newest.status);
  if (isRepeat) return { received: true, receipt: newest.receipt, note };

  await checkExercisesAreKnown(plan, env);

  const waiting = await env.DB.prepare(
    `SELECT count(*) AS count, ifnull(sum(length(CAST(json AS BLOB))), 0) AS bytes
     FROM plans WHERE status = 'waiting'`).first();
  if (waiting.count >= MAX_WAITING_PLANS) {
    refuse("plan", `${MAX_WAITING_PLANS} plans are already waiting. Ask the user to open the app, then send again.`);
  }
  if (waiting.bytes + size > MAX_WAITING_BYTES) {
    refuse("plan", "too large to add to the plans already waiting. The phone must fetch them first: " +
      "ask the user to open the app, then send again.");
  }

  const receipt = crypto.randomUUID().slice(0, 8);
  await env.DB.batch([
    env.DB.prepare("INSERT INTO plans VALUES (?, ?, ?, ?, 'waiting', '')")
      .bind(receipt, new Date(now).toISOString(), contentHash, text),
    // Keep the newest plans, counting the waiting ones first so none of them is dropped.
    env.DB.prepare(
      `DELETE FROM plans WHERE status <> 'waiting' AND receipt NOT IN
         (SELECT receipt FROM plans ORDER BY status = 'waiting' DESC, received_at DESC, rowid DESC LIMIT ?)`)
      .bind(MAX_WAITING_PLANS),
  ]);
  return { received: true, receipt, note };
}

// Every exercise a day uses must be in this plan's list, the phone's library or a waiting plan.
async function checkExercisesAreKnown(plan, env) {
  const library = (await storedDocument(env, "plan"))?.exercises;
  const { results: waiting } = await env.DB.prepare(
    `SELECT e.value->>'name' AS name
     FROM plans, json_each(CASE WHEN json_valid(plans.json) THEN plans.json ELSE '{}' END, '$.exercises') e
     WHERE plans.status = 'waiting'`).all();
  const known = new Set(
    [...plan.exercises, ...(Array.isArray(library) ? library : []), ...waiting]
      .map((exercise) => exercise?.name)
      .filter((name) => typeof name === "string")
      .map(nameKey));

  plan.planDays.forEach((day, d) => day.exercises.forEach((row, r) => {
    if (known.has(nameKey(row.exercise))) return;
    refuse(`planDays[${d}].exercises[${r}].exercise`,
      `'${row.exercise}' is not a known exercise. To add it, list it in "exercises".`);
  }));
}

async function lastSyncedAt(env) {
  const row = await env.DB.prepare("SELECT value FROM state WHERE key = 'last_synced_at'").first();
  return row?.value ?? null;
}

// The phone's "plan" or "body" document, or null when there is none or it can't be read.
async function storedDocument(env, name) {
  const row = await env.DB.prepare("SELECT json FROM documents WHERE name = ?").bind(name).first();
  try {
    return row ? JSON.parse(row.json) : null;
  } catch {
    return null;
  }
}

// ---- Checking what Muse sends ----

// Returns a tidy copy of the plan: names trimmed, keys always in this order, unknown keys dropped.
function cleanPlan(plan) {
  if (plan.version !== 1) refuse("version", "must be 1.");
  const exercises = list(plan.exercises, "exercises").map(cleanExercise);
  const days = list(plan.planDays, "planDays");
  if (days.length > MAX_DAYS) refuse("planDays", `at most ${MAX_DAYS} days.`);
  const planDays = days.map(cleanDay);
  const removeDays = list(plan.removeDays ?? [], "removeDays")
    .map((name, i) => cleanName(name, `removeDays[${i}]`));

  if (planDays.length === 0 && removeDays.length === 0) {
    refuse("planDays", "send at least one day, or name one in removeDays.");
  }
  const dayNames = new Set();
  planDays.forEach((day, i) => {
    if (dayNames.has(nameKey(day.name))) refuse(`planDays[${i}].name`, "this day is in the plan twice.");
    dayNames.add(nameKey(day.name));
  });
  removeDays.forEach((name, i) => {
    if (dayNames.has(nameKey(name))) refuse(`removeDays[${i}]`, "this day is also in planDays.");
  });
  return { version: 1, exercises, planDays, removeDays };
}

function cleanExercise(item, i) {
  const at = `exercises[${i}]`;
  object(item, at);
  if (typeof item.isUnilateral !== "boolean") refuse(`${at}.isUnilateral`, "must be true or false.");
  return {
    name: cleanName(item.name, `${at}.name`),
    primaryMuscles: list(item.primaryMuscles, `${at}.primaryMuscles`)
      .map((muscle, m) => string(muscle, `${at}.primaryMuscles[${m}]`)),
    equipment: string(item.equipment, `${at}.equipment`),
    isUnilateral: item.isUnilateral,
    defaultRestSeconds: integer(item.defaultRestSeconds, `${at}.defaultRestSeconds`, 0, MAX_REST_SECONDS),
    formCues: list(item.formCues, `${at}.formCues`).map((cue, c) => shortText(cue, `${at}.formCues[${c}]`)),
  };
}

function cleanDay(day, i) {
  const at = `planDays[${i}]`;
  object(day, at);
  const name = cleanName(day.name, `${at}.name`);
  const sortOrder = integer(day.sortOrder, `${at}.sortOrder`);
  const notes = day.notes == null ? null : shortText(day.notes, `${at}.notes`);
  const rows = list(day.exercises, `${at}.exercises`);
  if (rows.length < 1 || rows.length > MAX_EXERCISES_PER_DAY) {
    refuse(`${at}.exercises`, `a day needs 1 to ${MAX_EXERCISES_PER_DAY} exercises.`);
  }
  return { name, sortOrder, notes, exercises: rows.map((row, r) => cleanRow(row, `${at}.exercises[${r}]`)) };
}

// One exercise inside a day.
function cleanRow(row, at) {
  object(row, at);
  const reps = (field) =>
    row[field] == null ? null : integer(row[field], `${at}.${field}`, 1, MAX_REPS);
  const clean = {
    exercise: cleanName(row.exercise, `${at}.exercise`),
    targetSets: integer(row.targetSets, `${at}.targetSets`, 1, MAX_SETS),
    repRangeLow: reps("repRangeLow"),
    repRangeHigh: reps("repRangeHigh"),
    restSeconds: integer(row.restSeconds, `${at}.restSeconds`, 0, MAX_REST_SECONDS),
    notes: row.notes == null ? "" : shortText(row.notes, `${at}.notes`),
    supersetGroup: row.supersetGroup == null ? null : integer(row.supersetGroup, `${at}.supersetGroup`),
  };
  if (clean.repRangeLow !== null && clean.repRangeHigh !== null && clean.repRangeLow > clean.repRangeHigh) {
    refuse(`${at}.repRangeHigh`, "is lower than repRangeLow.");
  }
  return clean;
}

class BadInput extends Error {}

function refuse(field, reason) {
  throw new BadInput(`${field}: ${reason}`);
}

function refuseTooLarge() {
  refuse("plan", `is larger than ${MAX_PLAN_BYTES / 1000} KB.`);
}

function object(value, field) {
  if (!isObject(value)) refuse(field, "must be an object.");
}

function list(value, field) {
  if (!Array.isArray(value)) refuse(field, "must be a list.");
  return value;
}

function string(value, field) {
  if (typeof value !== "string") refuse(field, "must be text.");
  return value;
}

function shortText(value, field) {
  if (isLongerThan(string(value, field), MAX_TEXT_LENGTH)) {
    refuse(field, `at most ${MAX_TEXT_LENGTH} characters.`);
  }
  return value;
}

function cleanName(value, field) {
  const name = string(value, field).trim();
  if (name === "" || isLongerThan(name, MAX_NAME_LENGTH)) {
    refuse(field, `a name needs 1 to ${MAX_NAME_LENGTH} characters.`);
  }
  return name;
}

function integer(value, field, min = -Number.MAX_SAFE_INTEGER, max = Number.MAX_SAFE_INTEGER) {
  if (!Number.isSafeInteger(value)) refuse(field, "must be a whole number.");
  if (value < min || value > max) refuse(field, `must be from ${min} to ${max}.`);
  return value;
}

function date(value, field) {
  const time = /^\d{4}-\d{2}-\d{2}$/.test(value) ? Date.parse(`${value}T00:00:00Z`) : NaN;
  // Writing it out again catches days that don't exist, such as 30 February.
  if (Number.isNaN(time) || new Date(time).toISOString().slice(0, 10) !== value) {
    refuse(field, "must be a date written as yyyy-MM-dd.");
  }
  return value;
}

// Counts characters as the app does: an emoji made of several parts is one.
function isLongerThan(text, max) {
  if (text.length <= max) return false; // every character takes at least one unit of length
  let count = 0;
  // Stops as soon as the answer is known, however long the text is.
  for (const _ of new Intl.Segmenter().segment(text)) {
    if (++count > max) return true;
  }
  return false;
}

// How names are compared, the same as in the app. An accent can be part of its letter or a
// character of its own; NFC makes both the same, as Swift's == does.
function nameKey(name) {
  return name.trim().toLowerCase().normalize("NFC");
}

// Whether a stored value is a name that matches the key.
function isName(value, key) {
  return typeof value === "string" && nameKey(value) === key;
}

// ---- Shared ----

function ensureTables(db) {
  return db.batch(TABLES.map((sql) => db.prepare(sql)));
}

function setupProblem(env) {
  if (!env.DB) return "add the D1 database binding DB.";
  const names = ["APP_KEY", ...READERS.map((reader) => reader.secret)];
  if (!names.every((name) => env[name]?.length >= MIN_KEY_LENGTH)) {
    return `add the secrets ${names.join(" and ")}, each at least ${MIN_KEY_LENGTH} characters.`;
  }
  if (new Set(names.map((name) => env[name])).size < names.length) {
    return `${names.join(" and ")} must be different.`;
  }
  return null;
}

async function hasOneOf(request, keys) {
  const matches = await Promise.all(keys.map((key) => isKey(request, key)));
  return matches.includes(true);
}

// Compares fingerprints of the keys, so the time taken gives nothing away.
async function isKey(request, key) {
  const [sent, expected] = await Promise.all([
    sha256(request.headers.get("Authorization") ?? ""),
    sha256(`Bearer ${key}`),
  ]);
  return crypto.subtle.timingSafeEqual(sent, expected);
}

function sha256(text) {
  return crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
}

function hex(buffer) {
  return [...new Uint8Array(buffer)].map((byte) => byte.toString(16).padStart(2, "0")).join("");
}

function isObject(value) {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function isText(value) {
  return typeof value === "string" && value !== "";
}

function success(id, result) {
  return json({ jsonrpc: "2.0", id, result });
}

function failure(id, code, message, status, data) {
  return json({ jsonrpc: "2.0", id, error: { code, message, data } }, status);
}

function json(value, status = 200, headers = {}) {
  return Response.json(value, { status, headers: { "Cache-Control": "no-store", ...headers } });
}
