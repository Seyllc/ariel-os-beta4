// Ariel OS Beta 4 — connector (F4, sql/056). MCP streamable HTTP, JSON responses.
// A thin door: every tool call goes to public.ariel_os_connector(key, action, args).
// No logic here. The private URL carries ?access_key=<64 hex>; the database checks it.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";

const base = Deno.env.get("SUPABASE_URL")!;
const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const LIMIT = 65536;
const headers = {
  "content-type": "application/json; charset=utf-8",
  "cache-control": "no-store, private",
  "referrer-policy": "no-referrer",
  "x-content-type-options": "nosniff",
};
const reply = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers });
const rpcError = (id: unknown, code: number, message: string, status = 200) =>
  reply({ jsonrpc: "2.0", id, error: { code, message } }, status);

async function db(key: string, action: string, args: Record<string, unknown> = {}) {
  const r = await fetch(base + "/rest/v1/rpc/ariel_os_connector", {
    method: "POST",
    headers: { apikey: service, authorization: "Bearer " + service, "content-type": "application/json" },
    body: JSON.stringify({ p_key: key, p_action: action, p_args: args }),
  });
  if (!r.ok) {
    console.error("connector_rpc_http_status", r.status);
    throw new Error("backend_error");
  }
  return await r.json();
}

const none = { type: "object", properties: {}, additionalProperties: false };
const TOOLS = [
  { name: "bootstrap", description: "Start here, once per conversation. Returns the probe, the entry index (owner rules, domains and when to open each) and this connector's agent id. Stop once the question is answered.", inputSchema: none },
  { name: "index", description: "Open one domain the conversation touches (Progressive Retrieval). Without domain: the entry index again.", inputSchema: { type: "object", properties: { domain: { type: "string", description: "foundation, identity, work, office, finance, health, personal, therapy or profile" } }, additionalProperties: false } },
  { name: "rules", description: "Normal-level owner rules, for technical or operational work.", inputSchema: none },
  { name: "contract", description: "Read an area's contract before writing there (e.g. work.jobs, foundation.events, identity). It names the functions you may call.", inputSchema: { type: "object", properties: { area: { type: "string" } }, required: ["area"], additionalProperties: false } },
  { name: "browse", description: "List records of an area with filters (R3).", inputSchema: { type: "object", properties: { area: { type: "string" }, filters: { type: "object" }, cursor: { type: "string" }, limit: { type: "integer", minimum: 1, maximum: 50 } }, required: ["area"], additionalProperties: false } },
  { name: "about", description: "Everything known about one entity (person, place, unit, equipment, job) by id.", inputSchema: { type: "object", properties: { entity_id: { type: "string" } }, required: ["entity_id"], additionalProperties: false } },
  { name: "read", description: "Read rows of a view or table that a contract names (e.g. health.sleep_current). Read only. where = equality filters by column.", inputSchema: { type: "object", properties: { rel: { type: "string" }, where: { type: "object" }, limit: { type: "integer", minimum: 1, maximum: 200 } }, required: ["rel"], additionalProperties: false } },
  { name: "call", description: "Run a function a contract names, with named arguments (with or without the p_ prefix): captures (foundation.capture_event_internal), interpretations, domain writes and reads. Never free SQL. Errors come back with sqlstate and hint; follow the hint.", inputSchema: { type: "object", properties: { fn: { type: "string", description: "schema.function, as written in the contract" }, args: { type: "object" } }, required: ["fn"], additionalProperties: false } },
];
const NAMES = new Set(TOOLS.map((t) => t.name));
const INSTRUCTIONS = "Ariel OS Beta 4: the owner's continuity backend. Call bootstrap first and follow its owner_rules; open only the domain the conversation touches; read the contract before writing; write only through call.";

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: { allow: "POST, OPTIONS", "cache-control": "no-store" } });
  if (req.method !== "POST") return reply({ error: "streamable_http_post_required" }, 405);
  const key = new URL(req.url).searchParams.get("access_key") || "";
  if (!/^[a-f0-9]{64}$/.test(key)) return rpcError(null, -32001, "private connector URL required", 401);
  if (Number(req.headers.get("content-length") || "0") > LIMIT) return rpcError(null, -32600, "request too large", 413);
  try {
    const text = await req.text();
    if (new TextEncoder().encode(text).byteLength > LIMIT) return rpcError(null, -32600, "request too large", 413);
    let msg: any;
    try { msg = JSON.parse(text); } catch { return rpcError(null, -32700, "parse error", 400); }
    const id = msg?.id ?? null;
    const method = msg?.method;
    if (method === "notifications/initialized") return new Response(null, { status: 202, headers: { "cache-control": "no-store" } });

    if (method === "tools/call") {
      const name = String(msg?.params?.name || "");
      if (!NAMES.has(name)) return rpcError(id, -32602, "unknown tool");
      const args = msg?.params?.arguments ?? {};
      if (typeof args !== "object" || Array.isArray(args)) return rpcError(id, -32602, "arguments must be an object");
      const out = await db(key, name, args);
      if (out?.status === "denied") return rpcError(id, -32002, "invalid or revoked connector URL", 403);
      return reply({ jsonrpc: "2.0", id, result: { content: [{ type: "text", text: JSON.stringify(out) }], structuredContent: out, isError: out?.status === "error" } });
    }

    // Every other method: check the key first, cheaply.
    const ping = await db(key, "ping");
    if (ping?.status !== "ok") return rpcError(id, -32002, "invalid or revoked connector URL", 403);
    if (method === "initialize") {
      return reply({ jsonrpc: "2.0", id, result: { protocolVersion: "2025-03-26", capabilities: { tools: {} }, serverInfo: { name: "Ariel OS Beta 4", version: "4.0.0" }, instructions: INSTRUCTIONS } });
    }
    if (method === "ping") return reply({ jsonrpc: "2.0", id, result: {} });
    if (method === "tools/list") return reply({ jsonrpc: "2.0", id, result: { tools: TOOLS } });
    return rpcError(id, -32601, "method not found");
  } catch (_e) {
    return rpcError(null, -32603, "internal error", 500);
  }
});
