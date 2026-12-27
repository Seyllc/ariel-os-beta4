const fs=require('node:fs'),path=require('node:path'),pg=require('pg');
const turns=require('./turns.json');
async function open(){
 const local=process.env.WF_CONTAINER!=='yes';
 const db=new pg.Client({host:local?'127.0.0.1':'wfdb',port:local?55879:5432,user:'postgres',database:local?'postgres':'wf_lab',password:local?fs.readFileSync("pw","utf8").trim():process.env.WF_PASS,ssl:false});
 await db.connect();
 const q=async(s,a)=>(await db.query(s,a)).rows;
 if((await q("select to_regnamespace('foundation') as schema"))[0].schema)throw Error('Se necesita una instancia vacía');
 const dir=path.resolve(__dirname,'../../../sql');
 const files=fs.readdirSync(dir).filter(f=>/^\d{3}_.*\.sql$/.test(f)).sort();
 if(files.length!==77||files.some((f,i)=>Number(f.slice(0,3))!==i+1))throw Error('Se requiere 001–077');
 for(const f of files)await db.query(fs.readFileSync(path.join(dir,f),'utf8'));
 await q("set timezone='America/Chicago'");
 return {q,db}
}
async function seed(q,id){
 if(!Object.hasOwn(turns,id))throw Error('Caso desconocido');
 await q("begin");
 const one=async(s,...args)=>Object.values((await q('select '+s,args))[0])[0];
 const issue=label=>one('access_key from foundation.connector_issue_key($1)',label);
 const k=await issue('lab-fixture'), x=await issue('lab-x'),y=await issue('lab-y');
 const f4=async(key,action,args)=>one("public.ariel_os_connector($1,$2,$3::jsonb)",key,action,JSON.stringify(args));
 const call=async(fn,args)=>{const r=await f4(k,'call',{fn,args});if(r.status!=='ok')throw Error(JSON.stringify(r));return r.result};
 const capture=async(ref,text,at=null)=>(await call('foundation.capture_event_internal',{source_kind:'fixture',source_ref:'fictional:'+ref,raw_text:text,raw_payload:{synthetic:true},occurred_at:at}))[0].event_id;
 const e=await capture('setup','Directorio ficticio');
 const reg=(kind,name,parent=null)=>one('identity.register($1,$2,$3)',kind,name,parent);
 const sites={},units={};
 for(const s of ['901 Pino','410 Roble','410 Robles','77 Cedro','12 Maple']){
  sites[s]=await reg('site',s);
  for(const u of s==='901 Pino'?['A','B']:['1'])units[s+u]=await reg('unit',u,sites[s]);
 }
 for(const [n,u] of [['Boiler','B'],['llave de cocina','A'],['puerta de garaje','A']])await reg('equipment',n,units['901 Pino'+u]);
 const people=[];
 for(const name of ['Compañía Ficticia','Inquilina Prueba','Ayudante Iván','Contratista Tomás','Rita']){
  people.push(await one("entity_id from identity.register_party($1,$2,$3,'owner_stated',$4)",people.length?'person':'organization',name,JSON.stringify([{kind:'email',value:'fake'+people.length+'@example.invalid'}]),e));
 }
 const rel=(a,p,b)=>one("relation_id from identity.assert_relation($1,$2,$3,'owner_stated',$4)",a,p,b,e);
 for(const s of Object.keys(sites).slice(0,3))await rel(people[0],'manages',sites[s]);
 await rel(people[1],'tenant_of',units['901 PinoA']);await rel(people[4],'coordinates_for',people[0]);
 const visit=(key,day,a,b)=>({key,state:'CONFIRMED',start:'2026-12-'+day+'T'+a+':00:00-06:00',end:'2026-12-'+day+'T'+b+':00:00-06:00'});
 const job=async(system,ref,title,site,unit,state,extra={})=>{
 const event_id=await capture(ref,title);
 const interpretation={domain:'work',summary:title,job:{system,ref,title,site,unit,state:{state}},...extra};
 await call('foundation.submit_interpretation',{event_id,submission_ref:'fixture:'+ref,reported_agent:'fixture',interpretation});
 if(!await one('exists(select from work.job where ref=$1)',ref))throw Error(ref+JSON.stringify(await q("select * from work.operational_receipts($1,10)",[event_id])));
 };
 const boiler={};
 if(id==='6')Object.assign(boiler,{visit:visit('9002-v1','12','15','17'),time_marks:[{visit_key:'9002-v1',kind:'ARRIVAL',at:'2026-12-12T15:05:00-06:00',origin:'STATED'}]});
 if(id==='7')boiler.visit={key:'9002-v2',state:'PROPOSED'};
 if(['7','8'].includes(id))boiler.items=[{key:'check',site:'901 Pino',unit:'B',category:'maintenance',action:'inspect',summary:'Revisión inicial',kind:'OBSERVATION',pending:id==='7'?[{key:'vent',type:'DECISION',label:'salida del extractor',options:['pared','ventana'],decider:'Rita',reason:'Falta elegir salida'}]:[{key:'p1',type:'VERIFY',label:'medir presión'},{key:'p2',type:'RESOURCE',label:'válvula de alivio',resource:'válvula de alivio'}]}];
 await job('ficticia','9001','Puerta de garaje','901 Pino','A','SCHEDULED',{visit:visit('9001-v1','08','09','12')});
 await job('ficticia','9002','Boiler','901 Pino','B','OPEN',boiler);
 await job('internal','cedro-1','Reparación','77 Cedro','1','OPEN',id==='19'?{visit:visit('cedro-v1','08','16','18')}:{});
 await job('internal','maple-1','Baño','12 Maple','1','IN_PROGRESS');
 if(id==='5')await job('otraapp','5551','Dishwasher no drena','901 Pino','A','OPEN');
 if(id==='9b'){
 const t=turns['9a'][0],eid=await capture('previous',t.text,t.occurred_at);
 await one("therapy.open_episode('wf-mixed','Relato ficticio',$1)",eid);
 if(await one('technical_state from foundation.event_processing where event_id=$1',eid)!=='DONE')throw Error('9b not DONE');
 }
 if(id==='10'){
 const eid=await capture('cartridge','Cambio de cartucho Delta');
 await call('foundation.submit_interpretation',{event_id:eid,submission_ref:'fixture:cart',reported_agent:'fixture',interpretation:{domain:'work',summary:'Cambio de cartucho',items:[{key:'cart',kind:'ACTION',category:'plumbing',action:'replace_cartridge',summary:'Cambio de cartucho Delta',site:'901 Pino',unit:'A',equipment:'llave de cocina'}]}});
 }
 return {x,y,f4};
}
module.exports={open,seed,turns};
