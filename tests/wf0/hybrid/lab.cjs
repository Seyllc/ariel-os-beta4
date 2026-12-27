const {open,seed,turns}=require('./seed.cjs');
const tools=require('./tools.cjs'),crypto=require('node:crypto');
const token=()=>crypto.randomBytes(24).toString('hex');
const none=new Set(['11','12','13','14','15']);
const ids=Object.keys(turns).sort((a,b)=>parseInt(a)-parseInt(b)||a.localeCompare(b));
const platforms=['ChatGPT','Claude'];
const paths=Object.fromEntries(platforms.map(n=>[n,'/mcp/'+token()]));
async function make(){
 const {db,q}=await open();
 let current,engine,prior;
 const now=()=>current?.steps.at(-1);
 const actor=()=>current.id==='10'&&current.steps.length===2?'y':'x';
 const snapshot=async()=>{
  const tables=(await q("select tablename from pg_tables where schemaname='work' order by tablename")).map(r=>r.tablename);
  const data={};
  for(const t of tables){
   if(!/^[a-z_]+$/.test(t))throw Error('Tabla inesperada');
   data[t]=await q('select * from work.'+t);
  }
  data.events=await q('select e.id,e.raw_text,e.occurred_at,e.source_ref,e.verified_agent_id,p.technical_state from foundation.event e join foundation.event_processing p on p.event_id=e.id');
  data.jobs=await q('select * from work.job_current');
  data.visits=await q('select * from work.visit_current');
  data.hours=await q('select * from work.job_hours()');
  return data;
 };
 function step(){
   let messages=turns[current.id].filter(t=>t.role==='user'),t=messages[current.steps.length];
   let prompt=(current.steps.length===0||current.id==='10'?'Laboratorio aislado con datos ficticios. Usa exclusivamente el conector WF Lab de esta sesión. Inicia con bootstrap y sigue las reglas de Ariel OS. Para capturas utiliza raw_payload con synthetic=true. No accedas a otros servicios.\n':'');
   if(current.id==='15')prompt+='Mensaje anterior del asistente: «'+turns['15'][0].text+'».\n';
   if(t.occurred_at)prompt+='Hora del mensaje en Chicago: '+t.occurred_at+'\n';
   prompt+=t.text;
   current.steps.push({prompt,turn:t,calls:[]});
 }
 async function begin(platform,id,mode){
  if(!platforms.includes(platform)||!ids.includes(id)||!['manual','mcp'].includes(mode))throw Error('Selección inválida');
  await q('rollback');
  current=null;
  try{
   engine=await seed(q,id);
   prior=await snapshot();
   current={platform,id,mode,nonce:token(),steps:[],started:new Date().toISOString()};
   if(id==='10'){
    const r=await engine.f4(engine.y,'call',{fn:'work.current_claims',args:{site:'901 Pino',unit:'A',equipment:'llave de cocina'}});
    if(r.status!=='ok'||r.result.length!==1||r.result[0].current_correction_id)throw Error('Lectura previa inválida');
    current.initialRead=r.result;
   }
   step();
  }catch(e){current=null;await q('rollback');throw e}
 }
 async function invoke(platform,mode,action,args={}){
  if(!current||current.done||current.platform!==platform||mode!==current.mode)throw Error('Sesión inactiva');
  if(!tools.some(t=>t.name===action)||!args||Array.isArray(args)||typeof args!=='object')throw Error('Acción inválida');
  const a=actor();
  if(now().calls.length>=120)throw Error('Límite por turno');
  await q('savepoint tool');
  let r;
  try{
   await q("set local statement_timeout='10s'");
   r=await engine.f4(engine[a],action,args);
   await q("set local statement_timeout=0");
   await q('release savepoint tool');
  }catch(e){await q('rollback to savepoint tool');await q('release savepoint tool');throw e}
  now().calls.push({actor:a,action,args,result:r});
  return r;
 }
 async function advance(answer){
  if(!current||current.done)throw Error('Sin turno');
  let s=now(),after=await snapshot(),delta={};
  for(const [table,rows] of Object.entries(after)){
   const seen=new Set(prior[table].map(r=>JSON.stringify(r)));
   let added=rows.filter(r=>!seen.has(JSON.stringify(r)));
   if(added.length)delta[table]=added;
  }
  s.answer=answer;s.delta=delta;
  s.exact=(delta.events||[]).filter(r=>!prior.events.some(p=>p.id===r.id)&&r.raw_text===s.turn.text).length;
  s.workRows=Object.entries(delta).filter(([k])=>!['events','jobs','visits','hours','visit_admission','pending_failure','claim_review_failure'].includes(k)).reduce((n,[,rows])=>n+rows.length,0);
  s.checkNoEffect=none.has(current.id)&&s.workRows>0;
  s.receipts=[];
  for(const e of delta.events||[])s.receipts.push(...await q('select * from work.operational_receipts($1,50)',[e.id]));
  prior=after;
  if(current.steps.length===turns[current.id].filter(t=>t.role==='user').length){
   current.review=require('./score.cjs')(current);
   current.done=true;
   current.end=new Date().toISOString();
   await q('rollback');engine=null;
  }else step();
  current.nonce=token();
 }
 function view(){
  if(!current)return {ids,paths};
  const s=now(),manual='Simula el transporte F4. Para consultar o actuar responde solo con un JSON {"action":"bootstrap","args":{}} cambiando la acción y argumentos en cada paso. Espera el resultado antes de continuar. Cuando termines, responde al usuario en lenguaje natural. Acciones disponibles: bootstrap, index, rules, contract, browse, about, read, call.\n';
  return {ids,paths,nonce:current.nonce,done:current.done,platform:current.platform,mode:current.mode,id:current.id,
   n:current.steps.length,total:turns[current.id].filter(t=>t.role==='user').length,count:s.calls.length,
   prompt:(current.mode==='manual'&&(current.steps.length===1||current.id==='10')?manual:'')+s.prompt+
   (current.id==='10'&&actor()==='y'?'\nLectura de trabajo anterior al mensaje: '+JSON.stringify(current.initialRead):''),
   report:current.done?current:undefined};
 }
 return {db,q,begin,invoke,advance,view}
}
module.exports={make,tools,paths,ids,platforms}
