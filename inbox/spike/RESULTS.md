# Step 1 results: can Muse use a small web inbox?

Tested 2026-12-26 with `worker.js` (made-up data, nothing stored) on Cloudflare's free plan.
**Decided by the user: MCP only**, so other AI apps can be connected later.

| Check | MCP server (chosen) | Plain web API (tested first, commit `6234846`) |
|---|---|---|
| Muse reads a workout | Works, every set correct | Works, every set correct |
| Muse sends a plan | Works, receipt code matched the logs | Works, status 201 in the logs |
| New chat, no setup repeated | Works, seen in the logs | Works, as reported by the user |

The iPhone reaches the inbox in Safari, on home Wi-Fi and on mobile data.
Not tested: Muse's scheduled tasks, and Muse in WhatsApp.

## How Muse was connected (MCP)

1. In the Muse app, the user sent the server URL (ending in `/mcp`), the transport
   (Streamable HTTP) and the auth type (`api_key`, placement `bearer_header`).
2. The key is entered in Muse's Secure Vault prompt, never in the chat. When the connector was
   switched from the API to MCP, Muse reused the stored key without asking again.
3. Muse listed the two tools, then read the workout.

## Worth knowing

- Muse speaks the older MCP style: version `2025-11-25`, with an `initialize` call. The
  July 2026 style (`2026-07-28`) passes local checks but no real AI app has used it here.
- Muse sends the user agent `Muse-Workout-Inbox/1.0`. Cloudflare did not block it.
- Muse sent the plan in our plan format, including the `exercises` list.
- Muse says it re-reads before retrying an uncertain send. The same plan arriving twice must
  count as one.
- In Cloudflare, add the key as type **Secret**. As **Text**, the value stays readable there.
