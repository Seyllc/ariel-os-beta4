// Optional Node 24+ loopback test of the actual Edge handler, using an isolated
// PG17-compatible fixture adapter with query(sql, params) and exec(sql).
// The adapter is supplied by the test runner; never run against hosted data.
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { stripTypeScriptTypes } from 'node:module';
import { randomUUID } from 'node:crypto';
const bind = async fn => {
  const server = createServer(async (req, res) => {
    try {
      const chunks = [];
      for await (const chunk of req) chunks.push(chunk);
      const body = Buffer.concat(chunks);
      const request = new Request('http://127.0.0.1' + req.url, {
        method: req.method, headers: req.headers,
        ...(req.method === 'POST' ? {body} : {})
      });
      const response = await fn(request);
      res.writeHead(response.status, Object.fromEntries(response.headers));
      res.end(Buffer.from(await response.arrayBuffer()));
    } catch { res.writeHead(500); res.end(); }
  });
  await new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(0, '127.0.0.1', resolve);
  });
  return { server, url: 'http://127.0.0.1:' + server.address().port };
};
const close = s => new Promise(resolve => s.close(resolve));

export async function runObserverHttpFixture(db) {
  let backend, front;
  const previousDeno = globalThis.Deno;
  await db.exec('BEGIN');
  try {
    const suffix = randomUUID();
    const k = (await db.query("select access_key,key_id,agent_id from foundation.connector_issue_key($1)", ['fixture-observer-http-'+suffix])).rows[0];
    const ordinary = (await db.query("select access_key,agent_id from foundation.connector_issue_key($1)", ['fixture-ordinary-http-'+suffix])).rows[0];
    await db.query("update foundation.connector_key set observer_lane='synthetic',observer_domains=array['work'] where id=$1", [k.key_id]);
    const e = (await db.query("select event_id from foundation.capture_event_internal('chat',$1,'PRIVATE_SYNTHETIC_HTTP_159',$2::jsonb,null,$3)", [suffix,JSON.stringify({synthetic:true,domains:['work','therapy']}),ordinary.agent_id])).rows[0];
    backend = await bind(async request => {
      if (request.method!=='POST' || new URL(request.url).pathname!=='/rest/v1/rpc/ariel_os_connector') return new Response(null,{status:404});
      const x=await request.json();
      const r=await db.query("select public.ariel_os_connector($1,$2,$3::jsonb) as value",[x.p_key,x.p_action,JSON.stringify(x.p_args)]);
      return Response.json(r.rows[0].value);
    });
    // The import is a Deno runtime type declaration only; the handler body is
    // unchanged. A Deno.serve shim exposes the actual handler over loopback.
    let handler;
    globalThis.Deno = {env:{get:n=>n==='SUPABASE_URL'?backend.url:'fictional_only'},serve:f=>{handler=f}};
    const ts=(await readFile(new URL('../../supabase/functions/ariel-os-beta4-mcp/index.ts',import.meta.url),'utf8')).replace(/^import "jsr:[^"]+";\s*$/m,'');
    await import('data:text/javascript;base64,'+Buffer.from(stripTypeScriptTypes(ts,{mode:'strip'})).toString('base64'));
    assert.equal(typeof handler,'function');
    front=await bind(handler);
    const rpc=async (key,method,params={})=>{
      const res=await fetch(front.url+'/?access_key='+encodeURIComponent(key),{
        method:'POST',headers:{'content-type':'application/json'},
        body:JSON.stringify({jsonrpc:'2.0',id:1,method,params})
      });
      return {http:res.status,body:await res.json()};
    };
    const call=(key,name,args={})=>rpc(key,'tools/call',{name,arguments:args});
    assert.equal((await rpc(k.access_key,'initialize')).http,200);
    const list=await rpc(k.access_key,'tools/list');
    assert(list.body.result.tools.some(t=>t.name==='browse'));
    // Tools/list is generic; it is not proof of authorization.
    const b=(await call(k.access_key,'bootstrap')).body.result.structuredContent;
    assert.equal(b.connector.agent_id,k.agent_id);
    assert.equal(b.connector.label,'fixture-observer-http-'+suffix);
    let r=(await call(k.access_key,'browse',{area:'foundation.events'})).body.result.structuredContent;
    assert.equal(r.status,'ok');
    const row=r.result.rows.find(x=>x[0]===e.event_id);
    assert(row && row[3]==='EXCLUDED' && row.slice(4).every(x=>x===null));
    assert(!JSON.stringify(r).includes('PRIVATE_SYNTHETIC_HTTP_159'));
    const args={fn:'foundation.event_source',args:{event_id:e.event_id}};
    const blocked=(await call(k.access_key,'call',args)).body.result.structuredContent;
    assert.equal(blocked.sqlstate,'42501');
    assert(!JSON.stringify(blocked).includes('PRIVATE_SYNTHETIC_HTTP_159'));
    const ordinarySource=(await call(ordinary.access_key,'call',args)).body.result.structuredContent;
    assert(JSON.stringify(ordinarySource).includes('PRIVATE_SYNTHETIC_HTTP_159'));
    await db.query("select foundation.connector_revoke_key($1,'fixture')",[k.key_id]);
    assert.equal((await rpc(k.access_key,'initialize')).http,403);
    assert.equal((await call(k.access_key,'browse',{area:'foundation.events'})).http,403);
    console.log('F4 observer HTTP PASS: initialize, list, verified bootstrap, R3, R4 denial, legacy source, revocation');
  } finally {
    if(front) await close(front.server);
    if(backend) await close(backend.server);
    globalThis.Deno=previousDeno;
    await db.exec('ROLLBACK');
  }
}
