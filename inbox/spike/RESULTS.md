# Step 1 results: can Muse use a small web inbox?

**Decided by the user, 2026-12-26: MCP only**, so other AI apps can be connected later.
`worker.js` is now an MCP test server. Muse has not been tested with it yet; the results
below are from the plain web API version (commit `6234846`).

Tested 2026-12-26 with `worker.js` (made-up data, nothing stored) on Cloudflare's free plan.

| Check | Result |
|---|---|
| Muse reads a workout (plain web API, bearer key) | Works. Every set correct, including left/right and bodyweight |
| Muse sends a plan (`POST /plan`) | Works. Status 201 in Cloudflare's logs, in our plan format |
| New chat, no setup repeated | Works, as reported by the user |
| iPhone reaches the inbox | Works in Safari, on home Wi-Fi and on mobile data |
| MCP server | Not tested yet |
| Scheduled tasks in Muse, WhatsApp | Not tested |

## How Muse was connected

1. In the Muse app, the user sent the hostname, the auth type (`api_key`, placement
   `bearer_header`), and a short description of the two operations.
2. The message asked Muse to start its Secure Vault setup, so the key stays out of the chat.
3. Muse saved the connector as "Workout Inbox" and checked the key with a read.

## Worth knowing

- Muse sends its own user agent, `Muse-Workout-Inbox/1.0`. Cloudflare did not block it.
- Muse says it re-reads before retrying an uncertain send, and asks for sends that are safe
  to repeat. The same plan arriving twice must count as one.
- In Cloudflare, add the key as type **Secret**. As **Text**, the value stays readable there.
