// THROWAWAY (slice 8, step 1): proves whether Muse can use a small MCP server.
// Holds one made-up workout and stores nothing.
// Needs one Secret in Cloudflare: MUSE_KEY. The MCP address ends in /mcp.
//
// MCP changed in July 2026. "Modern" requests carry their version in _meta;
// "legacy" ones start with an "initialize" call. This answers both.

const MODERN = "2026-07-28";
const LEGACY = ["2025-11-25", "2025-06-18", "2025-03-26"];
const MAX_BODY_BYTES = 100_000;
const SERVER_INFO = { name: "workout-inbox", version: "0.1.0" };
const INSTRUCTIONS =
  "The user's workout app. Weights are in kg. weightKg null means bodyweight. " +
  "Left and right rows with the same setIndex are one set.";

const MADE_UP_WORKOUTS = {
  version: 1,
  workouts: [
    {
      date: "2026-01-09",
      title: "MCP Test - Green Falcon",
      planDay: null,
      durationMin: 52,
      source: "app",
      sets: [
        { exercise: "Leg Press", setIndex: 0, weightKg: 87.5, reps: 13 },
        { exercise: "Leg Press", setIndex: 1, weightKg: 92.5, reps: 9 },
        { exercise: "Single-Arm Cable Lat Pulldown", setIndex: 0, side: "left", weightKg: 16.5, reps: 12 },
        { exercise: "Single-Arm Cable Lat Pulldown", setIndex: 0, side: "right", weightKg: 16.5, reps: 10 },
        { exercise: "Push-Up", setIndex: 0, weightKg: null, reps: 17 },
      ],
    },
  ],
};

const TOOLS = [
  {
    name: "get_recent_workouts",
    title: "Get recent workouts",
    description: "Returns the user's recent workouts, set by set, in the app's history JSON format.",
    inputSchema: { type: "object", additionalProperties: false },
    annotations: { readOnlyHint: true },
  },
  {
    name: "send_plan",
    title: "Send a plan",
    description:
      "Drops off a workout plan in the app's plan JSON format. The user reviews it in the app " +
      "before anything changes. Returns a receipt code.",
    inputSchema: {
      type: "object",
      properties: {
        version: { type: "integer", const: 1 },
        exercises: { type: "array", items: { type: "object" } },
        planDays: { type: "array", items: { type: "object" } },
      },
      required: ["version", "exercises", "planDays"],
    },
    annotations: { readOnlyHint: false, destructiveHint: false },
  },
];

export default {
  async fetch(request, env) {
    const { pathname, origin } = new URL(request.url);
    const seen = {};
    const response = await answer(request, env, pathname, origin, seen);
    // Shows up in Cloudflare under Observability. Never logs the key itself.
    console.log(JSON.stringify({
      httpMethod: request.method,
      path: pathname,
      status: response.status,
      sentAuthorization: request.headers.has("Authorization"),
      sentOrigin: request.headers.get("Origin"),
      versionHeader: request.headers.get("MCP-Protocol-Version"),
      userAgent: request.headers.get("User-Agent"),
      ...seen,
    }));
    return response;
  },
};

async function answer(request, env, pathname, origin, seen) {
  if (!env.MUSE_KEY) return json({ error: "Setup not finished: add the secret MUSE_KEY." }, 500);

  const sentOrigin = request.headers.get("Origin");
  if (sentOrigin && sentOrigin !== origin) return json({ error: "Origin not allowed." }, 403);

  if (!(await hasValidKey(request, env.MUSE_KEY))) {
    const body = { error: "The inbox is working, but this request has no valid key." };
    return json(body, 401, { "WWW-Authenticate": "Bearer" });
  }
  if (pathname !== "/mcp") return json({ error: "Not found. The MCP address ends in /mcp." }, 404);
  if (request.method !== "POST") return json({ error: "Use POST." }, 405, { Allow: "POST" });

  const body = await request.arrayBuffer();
  if (body.byteLength > MAX_BODY_BYTES) return failure(null, -32600, "Request is too large.", 413);

  let message;
  try {
    message = JSON.parse(new TextDecoder().decode(body));
  } catch {
    return failure(null, -32700, "Not valid JSON.", 400);
  }
  if (message?.jsonrpc !== "2.0" || typeof message.method !== "string") {
    return failure(null, -32600, "Not a JSON-RPC request.", 400);
  }
  seen.rpcMethod = message.method;
  if (message.id === undefined) return new Response(null, { status: 202 });

  const bodyVersion = message.params?._meta?.["io.modelcontextprotocol/protocolVersion"];
  seen.style = bodyVersion ? "modern" : "legacy";
  seen.tool = message.params?.name;
  return bodyVersion ? answerModern(request, message, bodyVersion) : answerLegacy(request, message);
}

function answerModern(request, { id, method, params }, version) {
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
  if (method === "tools/list") return done({ tools: TOOLS, ...cache });
  if (method === "tools/call") return callTool(id, params, done);
  return failure(id, -32601, "Method not found", 404);
}

function answerLegacy(request, { id, method, params }) {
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
  if (method === "tools/list") return done({ tools: TOOLS });
  if (method === "tools/call") return callTool(id, params, done);
  return failure(id, -32601, "Method not found", 200);
}

function callTool(id, params, done) {
  const reply = (value, isError = false) =>
    done({ content: [{ type: "text", text: JSON.stringify(value) }], isError });

  if (params?.name === "get_recent_workouts") return reply(MADE_UP_WORKOUTS);
  if (params?.name === "send_plan") {
    const plan = params.arguments;
    if (!Array.isArray(plan?.planDays)) return reply({ error: "planDays is missing." }, true);
    // A code Muse can only know if its request really arrived here.
    const receipt = crypto.randomUUID().slice(0, 8);
    console.log(JSON.stringify({ receipt, received: JSON.stringify(plan) }));
    return reply({ received: true, receipt, planDays: plan.planDays.length });
  }
  return failure(id, -32602, "Unknown tool", 200);
}

async function hasValidKey(request, key) {
  const [sent, expected] = await Promise.all([
    sha256(request.headers.get("Authorization") ?? ""),
    sha256(`Bearer ${key}`),
  ]);
  return crypto.subtle.timingSafeEqual(sent, expected);
}

function sha256(text) {
  return crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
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
