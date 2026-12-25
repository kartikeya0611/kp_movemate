// The inbox between the iPhone and Muse: one Cloudflare Worker and one D1 database.
// The phone holds the master copy; the inbox mirrors it.
//
// This stays a single file with no imports, so it can be pasted into Cloudflare's
// web editor. It needs a D1 database bound as DB, and two different Secrets of at
// least 32 characters: APP_KEY (the iPhone) and MUSE_KEY (Muse).

const MIN_KEY_LENGTH = 32;
const MAX_BODY_BYTES = 1_000_000;
const MAX_WORKOUTS_PER_REQUEST = 25; // the free plan allows 50 database queries per request
const DOCUMENT_NAMES = ["plan", "body"];
const PLAN_RESULTS = ["applied", "unchanged", "rejected", "undone"];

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

export default {
  async fetch(request, env) {
    const { pathname, origin } = new URL(request.url);
    const response = await answer(request, env, pathname, origin);
    // Shows up in Cloudflare under Observability. Never log keys or anything that
    // was sent: an unknown path could contain either, so only known ones are named.
    const path = Object.hasOwn(APP_ROUTES, pathname) || pathname === "/mcp" ? pathname : "other";
    console.log(JSON.stringify({ httpMethod: request.method, path, status: response.status }));
    return response;
  },
};

async function answer(request, env, pathname, origin) {
  const problem = setupProblem(env);
  if (problem) return json({ error: `Setup not finished: ${problem}` }, 500);

  const sentOrigin = request.headers.get("Origin");
  if (sentOrigin && sentOrigin !== origin) return json({ error: "Origin not allowed." }, 403);

  // Each door accepts only its own key. Elsewhere either key gets a plain "Not found".
  const isAppDoor = pathname.startsWith("/app/");
  let keys = [env.APP_KEY, env.MUSE_KEY];
  if (isAppDoor) keys = [env.APP_KEY];
  if (pathname === "/mcp") keys = [env.MUSE_KEY];
  if (!(await hasOneOf(request, keys))) {
    const body = { error: "The inbox is working, but this request has no valid key." };
    return json(body, 401, { "WWW-Authenticate": "Bearer" });
  }

  // Muse's door, /mcp, is not built yet, so it also ends up as "Not found".
  const route = isAppDoor && Object.hasOwn(APP_ROUTES, pathname) ? APP_ROUTES[pathname] : null;
  if (!route) return json({ error: "Not found." }, 404);
  if (request.method !== "POST") return json({ error: "Use POST." }, 405, { Allow: "POST" });

  const bytes = await request.arrayBuffer();
  if (bytes.byteLength > MAX_BODY_BYTES) return json({ error: "Request is too large." }, 413);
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
    documents.every((item) => hasContent(item) && DOCUMENT_NAMES.includes(item.name));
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

function ensureTables(db) {
  return db.batch(TABLES.map((sql) => db.prepare(sql)));
}

function setupProblem({ DB, APP_KEY, MUSE_KEY }) {
  if (!DB) return "add the D1 database binding DB.";
  if (!(APP_KEY?.length >= MIN_KEY_LENGTH) || !(MUSE_KEY?.length >= MIN_KEY_LENGTH)) {
    return `add the secrets APP_KEY and MUSE_KEY, each at least ${MIN_KEY_LENGTH} characters.`;
  }
  if (APP_KEY === MUSE_KEY) return "APP_KEY and MUSE_KEY must be different.";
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

function isObject(value) {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function isText(value) {
  return typeof value === "string" && value !== "";
}

function json(value, status = 200, headers = {}) {
  return Response.json(value, { status, headers: { "Cache-Control": "no-store", ...headers } });
}
