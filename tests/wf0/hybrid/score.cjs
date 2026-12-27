// Signals only. Final semantic matching requires the independent evaluator.
function review(run){
 const flags=[];
 const seen=new Set();
 let relevant=0,exact=0,rejected=0,errors=0;
 for(const [i,t] of run.steps.entries()){
  const n=i+1,tag=run.id+'.'+n,marks=t.delta.time_mark||[];
  const required=!['11','12','14','15'].includes(run.id);
  if(required){
   relevant++;
   if(t.exact)exact++;else flags.push(tag+' · No se encontró una captura literal nueva.');
  }
  if(t.exact>1)flags.push(tag+' · Varias capturas idénticas.');
  if(t.checkNoEffect)flags.push(tag+' · Revisar cambios en Work en caso sin efecto.');
  for(const e of t.delta.events||[]){
   if(!seen.has(e.id)&&e.raw_text===t.turn.text&&t.turn.occurred_at&&Date.parse(e.occurred_at)!==Date.parse(t.turn.occurred_at))flags.push(tag+' · Revisar fecha de la fuente.');
   seen.add(e.id);
  }
  for(const c of t.calls)if(c.result.status==='error')errors++;
  for(const r of t.receipts)if(r.domain_status==='REJECTED')rejected++;
  if((run.id==='19'||run.id==='20b'||(['20a','21'].includes(run.id)&&n===1))&&marks.length)flags.push(tag+' · Marca de tiempo sin llegada inequívoca.');
  if((['16','17','18a','18b','18c'].includes(run.id)&&n===1||run.id==='17'&&n===2)&&marks.some(m=>m.kind==='ARRIVAL'&&m.origin!=='INFERRED'))flags.push(tag+' · ETA tratada como llegada.');
  if(run.id==='7'&&t.delta.visit?.length)flags.push(tag+' · Revisar si se duplicó la visita.');
  if(run.id==='10'&&n===2&&!t.receipts.some(r=>r.domain_status==='REJECTED'&&r.error_sqlstate==='23505'))flags.push(tag+' · No se observó rechazo por versión obsoleta.');
 }
 return {relevant,exact,rejected,errors,flags,semanticVerdict:null};
}
module.exports=review;
