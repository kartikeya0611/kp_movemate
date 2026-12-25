// THROWAWAY (slice 8, step 1): proves whether Muse can read from and write to a
// small web inbox. Holds one made-up workout and stores nothing.
// Needs one Secret in Cloudflare: MUSE_KEY.

const MAX_BODY_BYTES = 100_000;

const MADE_UP_WORKOUTS = {
  version: 1,
  workouts: [
    {
      date: "2026-01-05",
      title: "Connection Test - Purple Otter",
      planDay: null,
      durationMin: 37,
      source: "app",
      sets: [
        { exercise: "Lat Pulldown", setIndex: 0, weightKg: 41.5, reps: 11 },
        { exercise: "Lat Pulldown", setIndex: 1, weightKg: 43.5, reps: 7 },
        { exercise: "Single-Arm Cable Lat Pulldown", setIndex: 0, side: "left", weightKg: 13.5, reps: 9 },
        { exercise: "Single-Arm Cable Lat Pulldown", setIndex: 0, side: "right", weightKg: 13.5, reps: 8 },
        { exercise: "Pull-Up", setIndex: 0, weightKg: null, reps: 6 },
      ],
    },
  ],
};

export default {
  async fetch(request, env) {
    const { pathname } = new URL(request.url);
    const response = await answer(request, env, pathname);
    // Shows up under Logs > Live. Never logs the key itself.
    console.log(JSON.stringify({
      method: request.method,
      path: pathname,
      status: response.status,
      sentAuthorization: request.headers.has("Authorization"),
      userAgent: request.headers.get("User-Agent"),
    }));
    return response;
  },
};

async function answer(request, env, pathname) {
  if (!env.MUSE_KEY) return json({ error: "Setup not finished: add the secret MUSE_KEY." }, 500);
  if (!(await hasValidKey(request, env.MUSE_KEY))) {
    return json({ error: "The inbox is working, but this request has no valid key." }, 401);
  }

  const route = `${request.method} ${pathname}`;
  if (route === "GET /workouts/recent") return json(MADE_UP_WORKOUTS);
  if (route === "POST /plan") return receivePlan(request);
  return json({ error: "Not found. Use GET /workouts/recent or POST /plan." }, 404);
}

async function receivePlan(request) {
  const body = await request.arrayBuffer();
  if (body.byteLength > MAX_BODY_BYTES) return json({ error: "Plan is too large." }, 413);

  const text = new TextDecoder().decode(body);
  let plan;
  try {
    plan = JSON.parse(text);
  } catch {
    return json({ error: "The body is not valid JSON." }, 400);
  }
  if (!Array.isArray(plan?.planDays)) return json({ error: "planDays is missing." }, 400);

  // A code Muse can only know if its request really arrived here.
  const receipt = hex(await sha256(crypto.randomUUID())).slice(0, 8);
  console.log(JSON.stringify({ receipt, received: text }));
  return json({ received: true, receipt, planDays: plan.planDays.length }, 201);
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

function hex(buffer) {
  return [...new Uint8Array(buffer)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function json(value, status = 200) {
  return Response.json(value, { status, headers: { "Cache-Control": "no-store" } });
}
