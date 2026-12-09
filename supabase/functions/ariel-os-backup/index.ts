// Ariel OS Beta 4 — backup door (B1, sql/061). No logic here.
// POST with header x-backup-key: <64 hex>. The key is single use and short lived;
// the owner's agent issues it with foundation.backup_issue_key(). The database
// checks it and returns the backup (public.ariel_os_backup). Deploy without JWT
// verification: the key is the credential.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";

const base = Deno.env.get("SUPABASE_URL")!;
const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const headers = {
  "content-type": "application/json; charset=utf-8",
  "cache-control": "no-store, private",
  "referrer-policy": "no-referrer",
  "x-content-type-options": "nosniff",
};

Deno.serve(async (req) => {
  if (req.method !== "POST") {
    return new Response(JSON.stringify({ status: "denied", reason: "POST only" }), { status: 405, headers });
  }
  const key = req.headers.get("x-backup-key") ?? "";
  if (!/^[a-f0-9]{64}$/.test(key)) {
    return new Response(JSON.stringify({ status: "denied", reason: "backup key required" }), { status: 401, headers });
  }
  const r = await fetch(base + "/rest/v1/rpc/ariel_os_backup", {
    method: "POST",
    headers: { apikey: service, authorization: "Bearer " + service, "content-type": "application/json" },
    body: JSON.stringify({ p_key: key }),
  });
  if (!r.ok) {
    console.error("backup_rpc_http_status", r.status);
    return new Response(JSON.stringify({ status: "error", reason: "backend_error" }), { status: 502, headers });
  }
  const body = await r.text();
  // A denial is a tiny object; a backup is megabytes. Parse only the small one.
  const denied = body.length < 512 && JSON.parse(body)?.status === "denied";
  return new Response(body, { status: denied ? 403 : 200, headers });
});
