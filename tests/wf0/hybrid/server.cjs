const http=require('node:http'),fs=require('node:fs'),path=require('node:path');
const {make,paths,tools}=require('./lab.cjs');
function start(lab,host='127.0.0.1'){
 let tail=Promise.resolve();
 function serve(port,remote){
  const server=http.createServer(async(req,res)=>{
   res.setHeader('Cache-Control','no-store');
   res.setHeader('X-Content-Type-Options','nosniff');
   res.setHeader('X-Frame-Options','DENY');
   res.setHeader('Content-Type','application/json');
   const send=(obj,status=200)=>{res.statusCode=status;res.end(JSON.stringify(obj))};
   const who=Object.keys(paths).find(p=>req.url===paths[p]);
   if(remote){
    if(!who||req.headers.origin)return send({},403);
   }else{
    if(req.headers.host!=='127.0.0.1:'+port)return send({},403);
    if(req.method==='GET'&&req.url==='/'){
     res.setHeader('Content-Type','text/html; charset=utf-8');
     res.setHeader('Content-Security-Policy',"default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; frame-ancestors 'none'");
     return res.end(fs.readFileSync(path.join(__dirname,'panel.html')))
    }
    if(req.url!=='/control'||req.headers.origin!=='http://127.0.0.1:'+port)return send({},403);
   }
   if(req.method!=='POST')return send({},405);
   if(!req.headers['content-type']?.startsWith('application/json'))return send({},415);
   let msg;
   try{
    let raw='';req.setEncoding('utf8');
    for await(const part of req){raw+=part;if(raw.length>100000)return send({},413)}
    msg=JSON.parse(raw);if(!msg||typeof msg!=='object')throw Error();
   }catch{return send({},400)}
   const ticket=lab.view().nonce;
   tail=tail.then(async()=>{
    if(remote){
     const {method,id,params}=msg;
     const reply=result=>send({jsonrpc:'2.0',id,result});
     if(method==='initialize')return reply({protocolVersion:'2025-03-26',capabilities:{tools:{}},serverInfo:{name:'WF Lab '+who,version:'1.0.0'},instructions:'Synthetic isolated lab. Use only these tools. Start with bootstrap. Capture synthetic:true only.'});
     if(method==='ping')return reply({});
     if(method==='tools/list')return reply({tools});
     if(method==='notifications/initialized')return send(undefined,202);
     if(method!=='tools/call')return send({jsonrpc:'2.0',id,error:{code:-32601,message:'Unknown method'}});
     if(ticket!==lab.view().nonce)throw Error('Turno cambiado');
     const out=await lab.invoke(who,'mcp',params.name,params.arguments);
     return reply({content:[{type:'text',text:JSON.stringify(out)}],isError:out.status==='error'});
    }
    if(msg.op==='state')return send(lab.view());
    if(msg.nonce!==lab.view().nonce)return send({error:'Recarga el panel.'},409);
    if(msg.op==='begin')await lab.begin(msg.platform,msg.caseId,msg.mode);
    else if(msg.op==='advance')await lab.advance(String(msg.answer||''));
    else if(msg.op==='call')return send(await lab.invoke(lab.view().platform,'manual',msg.action,msg.args));
    else return send({},400);
    send(lab.view());
   }).catch(e=>send(remote?{jsonrpc:'2.0',id:msg.id,error:{code:-32000,message:'Laboratorio inactivo o solicitud rechazada'}}:{error:e.message.slice(0,280)},remote?200:400));
  });
  server.listen(port,host);return server;
 }
 return [serve(8765,false),serve(8766,true)];
}
if(require.main===module)make().then(l=>start(l,process.env.WF_CONTAINER==='yes'?'0.0.0.0':'127.0.0.1')).catch(e=>{console.error(e.message);process.exit(1)});
module.exports=start;
