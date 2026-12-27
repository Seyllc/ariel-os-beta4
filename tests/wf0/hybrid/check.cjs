const {make,ids,platforms}=require('./lab.cjs'),assert=require('node:assert/strict');
(async()=>{const lab=await make();
try{
 let count=0;
 for(const platform of platforms)for(const id of ids){
  await lab.begin(platform,id,'mcp');
  const jobs=await lab.q('select ref,internal_state,organization from work.job_current');
  assert.equal(jobs.length,id==='5'?5:4);
  for(const [ref,state] of Object.entries({'9001':'SCHEDULED','9002':'OPEN','cedro-1':'OPEN','maple-1':'IN_PROGRESS'})){
   const j=jobs.find(j=>j.ref===ref);assert.equal(j.internal_state,state,id+' '+ref);
   assert.equal(j.organization,ref.startsWith('9')?'Compañía Ficticia':null);
  }
  const visits=await lab.q("select visit_key,state from work.visit_current");
  assert.equal(visits.length,['6','7','19'].includes(id)?2:1);
  assert(visits.some(v=>v.visit_key==='9001-v1'&&v.state==='CONFIRMED'));
  if(id==='7'||id==='8')assert.equal((await lab.q('select * from work.pending')).length,id==='7'?1:2);
  if(id==='6')assert.equal((await lab.q("select * from work.time_mark where kind='ARRIVAL'")).length,1);
  await assert.rejects(lab.invoke(platforms.find(p=>p!==platform),'mcp','bootstrap'));
  while(!lab.view().done){
    const r=await lab.invoke(platform,'mcp','bootstrap');
    assert.equal(r.status,'ok');
    await lab.advance('fixture only');count++;
  }
  assert(lab.view().report.steps.every(s=>s.exact===0&&s.workRows===0));
  assert.equal((await lab.q('select * from work.job')).length,0);
 }
 console.log(count,'turns; isolated fixtures PASS');
}finally{await lab.db.end()}
})().catch(e=>{console.error(e);process.exit(1)})
